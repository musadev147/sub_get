import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sub_get/services/course_video_service.dart';
import 'package:sub_get/theme.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:sub_get/widgets/admob_banner.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  final CourseVideoService _service = CourseVideoService();
  late Future<List<CourseVideo>> _videos;
  final Set<String> _unlockedCourseUrls = <String>{};
  AppUser? _currentUser;
  bool _isAdmin = false;
  bool _loadingUnlocks = true;

  @override
  void initState() {
    super.initState();
    _videos = _service.fetchVideos();
    _loadUnlocks();
    if (AuthService().isAdminAccount) {
      _isAdmin = true;
    }
    AuthService()
        .isCurrentUserAdmin()
        .then((value) {
          if (mounted) setState(() => _isAdmin = value || AuthService().isAdminAccount);
        })
        .catchError((_) {});
  }

  double _getRequiredPrice(CourseVideo video) {
    final clean = video.unlockRequirement.replaceAll(RegExp(r'[^0-9.]'), '');
    final parsed = double.tryParse(clean);
    if (parsed == null || parsed <= 0) return 0.50;
    return parsed;
  }

  bool _isCourseUnlocked(CourseVideo video) {
    if (_isAdmin) return true;
    if (_unlockedCourseUrls.contains(video.id) ||
        (video.videoUrl.isNotEmpty && _unlockedCourseUrls.contains(video.videoUrl))) {
      return true;
    }
    return false;
  }

  Future<void> _loadUnlocks() async {
    final user = await AuthService().getUser();
    if (user == null) {
      if (mounted) setState(() => _loadingUnlocks = false);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.id).get();
      final data = doc.data() ?? {};
      final ids = (data['unlockedCourseIds'] as List?)?.whereType<String>() ?? const <String>[];
      
      double parseCoin(dynamic val) {
        if (val == null) return 0.0;
        if (val is num) return val.toDouble();
        if (val is String) return double.tryParse(val) ?? 0.0;
        return 0.0;
      }
      final coin = parseCoin(data['coin'] ?? data['balance']);
      final updatedUser = AppUser(
        id: user.id,
        name: user.name,
        email: user.email,
        phone: user.phone,
        coin: coin,
        imageBase64: user.imageBase64,
        status: user.status,
        isVerified: user.isVerified,
      );

      if (mounted) {
        setState(() {
          _currentUser = updatedUser;
          _unlockedCourseUrls.addAll(ids);
          _loadingUnlocks = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUnlocks = false);
    }
  }

  Future<void> _unlockCourse(CourseVideo video, {bool openAfterUnlock = false}) async {
    final user = _currentUser ?? await AuthService().getUser();
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please log in first.')),
        );
      }
      return;
    }

    final price = _getRequiredPrice(video);
    final ref = FirebaseFirestore.instance.collection('users').doc(user.id);
    final doc = await ref.get();
    final data = doc.data() ?? <String, dynamic>{};

    double parseCoin(dynamic val) {
      if (val == null) return 0.0;
      if (val is num) return val.toDouble();
      if (val is String) return double.tryParse(val) ?? 0.0;
      return 0.0;
    }
    final currentCoin = parseCoin(data['coin'] ?? data['balance']);

    if (currentCoin < price && !_isAdmin) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF1B2940),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Course Locked', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: Text(
              'এই কোর্সটি আনলক করতে ওয়ালেটে কমপক্ষে ${price.toStringAsFixed(2)}¢ ব্যালেন্স থাকা প্রয়োজন।\n\nআপনার বর্তমান ব্যালেন্স: ${currentCoin.toStringAsFixed(2)}¢।\nহোম পেজ থেকে টাস্ক করে আরও ${(price - currentCoin).toStringAsFixed(2)}¢ ব্যালেন্স আয় করুন।',
              style: const TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('ঠিক আছে (Got it)', style: TextStyle(color: AppTheme.primaryLight)),
              ),
            ],
          ),
        );
      }
      return;
    }

    try {
      setState(() => _loadingUnlocks = true);
      final unlocked = List<String>.from(data['unlockedCourseIds'] ?? const []);
      if (!unlocked.contains(video.id)) {
        unlocked.add(video.id);
      }
      if (video.videoUrl.isNotEmpty && !unlocked.contains(video.videoUrl)) {
        unlocked.add(video.videoUrl);
      }

      await ref.set({'unlockedCourseIds': unlocked}, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          _unlockedCourseUrls.add(video.id);
          if (video.videoUrl.isNotEmpty) _unlockedCourseUrls.add(video.videoUrl);
          _loadingUnlocks = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Course "${video.title}" unlocked successfully!'),
            backgroundColor: Colors.green,
          ),
        );

        if (openAfterUnlock) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CourseVideoPlayerScreen(video: video),
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _loadingUnlocks = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to unlock: $error')),
        );
      }
    }
  }

  Future<void> _openVideo(CourseVideo video) async {
    if (_isCourseUnlocked(video)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CourseVideoPlayerScreen(video: video),
        ),
      );
      return;
    }

    final user = _currentUser ?? await AuthService().getUser();
    final price = _getRequiredPrice(video);
    final userCoin = user?.coin ?? 0.0;

    if (userCoin >= price || _isAdmin) {
      final shouldUnlock = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1B2940),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Unlock Course', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text(
            'এই কোর্সটির রিকোয়ারমেন্ট ${price.toStringAsFixed(2)}¢।\n\nআপনার ওয়ালেটে পর্যাপ্ত ব্যালেন্স রয়েছে (${userCoin.toStringAsFixed(2)}¢)।\nআপনি কি কোর্সটি আনলক করে এখনই দেখতে চান?',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6B48FF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Unlock & Watch'),
            ),
          ],
        ),
      );

      if (shouldUnlock == true) {
        await _unlockCourse(video, openAfterUnlock: true);
      }
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B2940),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Course Locked', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Complete Home tasks and maintain at least ${price.toStringAsFixed(2)}¢ in your wallet to unlock this course.\n\nYour current wallet balance: ${userCoin.toStringAsFixed(2)}¢.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it', style: TextStyle(color: AppTheme.primaryLight)),
          ),
        ],
      ),
    );
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && {'http', 'https'}.contains(uri.scheme)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Courses'),
        actions: [
          if (_currentUser != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2940),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monetization_on, color: Colors.amber, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${_currentUser!.coin.toStringAsFixed(1)}¢',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_isAdmin)
            IconButton(
              tooltip: 'Manage courses',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () async {
                await Navigator.of(context).pushNamed('/admin_courses');
                if (mounted) setState(() => _videos = _service.fetchVideos());
              },
            ),
        ],
      ),
      body: FutureBuilder<List<CourseVideo>>(
        future: _videos,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _emptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load courses',
              message: 'Check your connection and try again.',
              action: TextButton.icon(
                onPressed: () =>
                    setState(() => _videos = _service.fetchVideos()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            );
          }

          final videos = snapshot.data ?? const <CourseVideo>[];
          if (videos.isEmpty) {
            return _emptyState(
              icon: Icons.video_library_outlined,
              title: 'No courses yet',
              message:
                  'Add videos to the linked Google Sheet with columns: title, videoUrl, description, thumbnailUrl.',
            );
          }

          return Column(
            children: [
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: videos.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final video = videos[index];
                    return _courseCard(
                      video,
                      unlocked: _isCourseUnlocked(video),
                    );
                  },
                ),
              ),
              const AdMobBanner(),
            ],
          );
        },
      ),
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF6B48FF),
              icon: const Icon(Icons.edit_note, color: Colors.white),
              label: const Text(
                'কোর্স এডিট ও আপলোড',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () async {
                await Navigator.of(context).pushNamed('/admin_courses');
                if (mounted) setState(() => _videos = _service.fetchVideos());
              },
            )
          : null,
    );
  }

  Widget _courseCard(CourseVideo video, {required bool unlocked}) {
    final price = _getRequiredPrice(video);
    final userCoin = _currentUser?.coin ?? 0.0;
    final hasEnough = userCoin >= price || _isAdmin;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2940), Color(0xFF121D30)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border.withValues(alpha: 0.75)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openVideo(video),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2.8,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    video.thumbnailUrl.isNotEmpty
                        ? Image.network(
                            video.thumbnailUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _videoPlaceholder(),
                          )
                        : _videoPlaceholder(),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x33000000),
                            Colors.transparent,
                            Color(0x99000000),
                          ],
                          stops: [0, 0.45, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_circle_fill_rounded,
                              color: AppTheme.primaryLight,
                              size: 15,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'VIDEO COURSE',
                              style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: unlocked
                            ? const Color(0xCC6B48FF)
                            : const Color(0xCC111827),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.75),
                          width: 1.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x556B48FF),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Icon(
                          unlocked
                              ? Icons.play_arrow_rounded
                              : Icons.lock_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (video.description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      video.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.play_circle_outline_rounded,
                        color: AppTheme.primaryLight,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          unlocked
                              ? 'Watch course'
                              : (hasEnough
                                  ? 'Tap to unlock & watch'
                                  : 'Requirement: ${price.toStringAsFixed(2)}¢'),
                          style: TextStyle(
                            color: unlocked || hasEnough
                                ? AppTheme.primaryLight
                                : Colors.white60,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          unlocked
                              ? Icons.arrow_forward_rounded
                              : (hasEnough ? Icons.lock_open_rounded : Icons.lock_outline),
                          color: AppTheme.primaryLight,
                          size: 15,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 4,
                    children: [
                      if (!unlocked)
                        TextButton.icon(
                          onPressed: _loadingUnlocks
                              ? null
                              : () => _unlockCourse(video, openAfterUnlock: false),
                          icon: const Icon(Icons.lock_open, size: 16),
                          label: Text('Unlock · ${price.toStringAsFixed(2)}¢'),
                        ),
                      TextButton.icon(
                        onPressed: () {
                          if (unlocked) {
                            _openLink(video.videoUrl);
                          } else {
                            _openVideo(video);
                          }
                        },
                        icon: const Icon(Icons.folder_open, size: 16),
                        label: const Text('Drive link'),
                      ),
                      if (video.sourceUrl.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            if (unlocked) {
                              _openLink(video.sourceUrl);
                            } else {
                              _openVideo(video);
                            }
                          },
                          icon: const Icon(Icons.code, size: 16),
                          label: const Text('Source files'),
                        ),
                      if (_isAdmin)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF9D84FF),
                          ),
                          onPressed: () async {
                            await Navigator.of(context).pushNamed('/admin_courses');
                            if (mounted) setState(() => _videos = _service.fetchVideos());
                          },
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('Edit Course'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: AppTheme.primaryLight),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            ?action,
          ],
        ),
      ),
    );
  }

  Widget _videoPlaceholder() => Container(
    color: AppTheme.primary.withValues(alpha: 0.15),
    child: const Icon(
      Icons.play_circle_fill_rounded,
      color: AppTheme.primaryLight,
      size: 42,
    ),
  );
}

class CourseVideoPlayerScreen extends StatefulWidget {
  const CourseVideoPlayerScreen({super.key, required this.video});

  final CourseVideo video;

  @override
  State<CourseVideoPlayerScreen> createState() =>
      _CourseVideoPlayerScreenState();
}

class _CourseVideoPlayerScreenState extends State<CourseVideoPlayerScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;

  String? _getYouTubeId(String url) {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      if (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) {
        if (uri.host.contains('youtu.be')) {
          return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
        }
        if (uri.queryParameters.containsKey('v')) {
          return uri.queryParameters['v'];
        }
        if (uri.pathSegments.contains('embed')) {
          final index = uri.pathSegments.indexOf('embed');
          if (index + 1 < uri.pathSegments.length) return uri.pathSegments[index + 1];
        }
        if (uri.pathSegments.contains('shorts')) {
          final index = uri.pathSegments.indexOf('shorts');
          if (index + 1 < uri.pathSegments.length) return uri.pathSegments[index + 1];
        }
      }
    } catch (_) {}
    return null;
  }

  String? _getGoogleDriveFileId(String url) {
    try {
      final fileMatch = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(url);
      if (fileMatch != null) return fileMatch.group(1);

      final idMatch = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(url);
      if (idMatch != null) return idMatch.group(1);
    } catch (_) {}
    return null;
  }

  void _loadVideoContent() {
    final rawUrl = widget.video.videoUrl.trim();
    String target = rawUrl;
    if (rawUrl.isEmpty ||
        rawUrl.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c') ||
        rawUrl.contains('docs.google.com/spreadsheets')) {
      target = 'https://www.youtube.com/watch?v=J---aiyznGQ';
    }

    final ytId = _getYouTubeId(target);
    if (ytId != null && ytId.isNotEmpty) {
      // Embedding YouTube with proper Origin, Referer, and BaseUrl avoids Error 153 completely
      final html = '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <meta name="referrer" content="strict-origin-when-cross-origin">
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    html, body { width: 100%; height: 100%; background: #000; overflow: hidden; display: flex; align-items: center; justify-content: center; }
    iframe { width: 100%; height: 100%; border: none; }
  </style>
</head>
<body>
  <iframe 
    src="https://www.youtube-nocookie.com/embed/$ytId?autoplay=1&playsinline=1&enablejsapi=1&origin=https://www.youtube.com&rel=0&modestbranding=1" 
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share" 
    allowfullscreen
    referrerpolicy="strict-origin-when-cross-origin">
  </iframe>
</body>
</html>
''';
      _controller.loadHtmlString(html, baseUrl: 'https://www.youtube.com');
      return;
    }

    final driveId = _getGoogleDriveFileId(target);
    if (driveId != null && driveId.isNotEmpty) {
      _controller.loadRequest(Uri.parse('https://drive.google.com/file/d/$driveId/preview'));
      return;
    }

    final uri = Uri.tryParse(target);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      _controller.loadRequest(uri);
    }
  }

  Future<void> _openInExternalApp() async {
    final raw = widget.video.videoUrl.trim();
    String target = raw;
    if (raw.isEmpty ||
        raw.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c') ||
        raw.contains('docs.google.com/spreadsheets')) {
      target = 'https://www.youtube.com/watch?v=J---aiyznGQ';
    }

    final uri = Uri.tryParse(target);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url.trim());
            final scheme = (uri?.scheme ?? '').toLowerCase();
            if (scheme == 'http' || scheme == 'https' || scheme == 'about' || scheme == 'data') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
          onWebResourceError: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      );

    _loadVideoContent();
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.video.videoUrl.trim();
    final isYouTube = raw.contains('youtu') ||
        raw.isEmpty ||
        raw.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c') ||
        raw.contains('docs.google.com/spreadsheets');
    final isDrive = raw.contains('drive.google.com') || _getGoogleDriveFileId(raw) != null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          widget.video.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(
              isYouTube ? Icons.smart_display_rounded : Icons.open_in_new_rounded,
              color: isYouTube ? Colors.redAccent : Colors.white,
            ),
            tooltip: isYouTube ? 'Open in YouTube App' : 'Open in External App',
            onPressed: _openInExternalApp,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_isLoading)
                  const Center(
                    child: CircularProgressIndicator(color: AppTheme.primaryLight),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF1E293B),
            child: Row(
              children: [
                if (isYouTube) ...[
                  ElevatedButton.icon(
                    onPressed: _openInExternalApp,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF0000),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text(
                      'Open in YouTube App',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ] else if (isDrive) ...[
                  ElevatedButton.icon(
                    onPressed: _openInExternalApp,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1A73E8),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.add_to_drive, size: 18),
                    label: const Text(
                      'Open in Drive App',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white70, size: 20),
                  tooltip: 'Reload',
                  onPressed: () {
                    _loadVideoContent();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
