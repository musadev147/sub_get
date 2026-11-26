import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sub_get/theme.dart';

class TutorialVideoScreen extends StatefulWidget {
  final String videoUrl;
  final String title;

  const TutorialVideoScreen({
    super.key,
    required this.videoUrl,
    this.title = 'কীভাবে কাজ করবেন?',
  });

  @override
  State<TutorialVideoScreen> createState() => _TutorialVideoScreenState();
}

class _TutorialVideoScreenState extends State<TutorialVideoScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;

  String? _getYouTubeId(String url) {
    try {
      final uri = Uri.parse(url);
      if (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) {
        if (uri.host.contains('youtu.be')) {
          return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
        }
        if (uri.queryParameters.containsKey('v')) {
          return uri.queryParameters['v'];
        }
        if (uri.pathSegments.contains('embed')) {
          final index = uri.pathSegments.indexOf('embed');
          if (index + 1 < uri.pathSegments.length) {
            return uri.pathSegments[index + 1];
          }
        }
        if (uri.pathSegments.contains('v')) {
          final index = uri.pathSegments.indexOf('v');
          if (index + 1 < uri.pathSegments.length) {
            return uri.pathSegments[index + 1];
          }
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

      final trimmed = url.trim();
      if (trimmed.length >= 25 && !trimmed.contains('/') && !trimmed.contains('.')) {
        return trimmed;
      }
    } catch (_) {}
    return null;
  }

  String _formatUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final ytId = _getYouTubeId(trimmed);
    if (ytId != null && ytId.isNotEmpty) {
      return 'https://www.youtube.com/embed/$ytId?autoplay=1&playsinline=1';
    }
    final driveId = _getGoogleDriveFileId(trimmed);
    if (driveId != null && driveId.isNotEmpty) {
      return 'https://drive.google.com/file/d/$driveId/preview';
    }
    return trimmed;
  }

  @override
  void initState() {
    super.initState();
    final targetUrl = _formatUrl(widget.videoUrl);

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
          onWebResourceError: (error) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      );

    final ytId = _getYouTubeId(widget.videoUrl.trim());
    if (ytId != null && ytId.isNotEmpty) {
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
    src="https://www.youtube-nocookie.com/embed/$ytId?autoplay=1&playsinline=1&enablejsapi=1&origin=https://www.youtube.com&rel=0" 
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share" 
    allowfullscreen
    referrerpolicy="strict-origin-when-cross-origin">
  </iframe>
</body>
</html>
''';
      _controller.loadHtmlString(html, baseUrl: 'https://www.youtube.com');
    } else {
      final uri = Uri.tryParse(targetUrl);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        _controller.loadRequest(uri);
      }
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.videoUrl.trim());
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isYouTube = widget.videoUrl.contains('youtu');
    final isDrive = widget.videoUrl.contains('drive.google.com') ||
        _getGoogleDriveFileId(widget.videoUrl) != null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Reload Video',
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller.reload(),
          ),
          IconButton(
            tooltip: isYouTube
                ? 'Open in YouTube'
                : isDrive
                    ? 'Open in Google Drive'
                    : 'Open in Browser',
            icon: Icon(
              isYouTube
                  ? Icons.play_arrow_rounded
                  : isDrive
                      ? Icons.add_to_drive
                      : Icons.open_in_new,
              color: isYouTube ? Colors.redAccent : Colors.white,
            ),
            onPressed: _openExternal,
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppTheme.accent),
                  SizedBox(height: 12),
                  Text(
                    'ভিডিও লোড হচ্ছে...',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: AppTheme.cardBg,
            border: Border(top: BorderSide(color: AppTheme.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isDrive
                      ? 'ড্রাইভ ভিডিও প্লেয়ারে ট্যাপ করে প্লে করুন। ফুলস্ক্রিন দেখতে পারেন।'
                      : isYouTube
                          ? 'ভিডিও চলাকালীন কোনো সমস্যা হলে YouTube অ্যাপে দেখতে পারেন।'
                          : 'ভিডিওটি বড় স্ক্রিনে বা ব্রাউজারে দেখতে পারেন।',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isYouTube
                      ? Colors.redAccent
                      : isDrive
                          ? const Color(0xFF16A34A)
                          : AppTheme.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: _openExternal,
                icon: Icon(
                  isDrive ? Icons.add_to_drive : Icons.open_in_new,
                  size: 16,
                ),
                label: Text(
                  isYouTube
                      ? 'YouTube App'
                      : isDrive
                          ? 'Google Drive'
                          : 'Open Link',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
