import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sub_get/mock_database.dart' hide AppUser;
import 'package:sub_get/theme.dart';
import 'package:sub_get/services/firestore_service.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/services/email_service.dart';
import 'package:sub_get/services/app_update_service.dart';
import 'package:sub_get/services/support_channels_service.dart';
import 'package:sub_get/services/monetag_service.dart';
import 'package:sub_get/screens/create_campaign_screen.dart';
import 'package:sub_get/screens/tutorial_video_screen.dart';
import 'package:sub_get/screens/admin_courses_screen.dart';

class AdminPortalScreen extends StatefulWidget {
  const AdminPortalScreen({super.key});

  @override
  State<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends State<AdminPortalScreen> {
  int _currentTabIndex = 0;
  int _appsWorkSubTab = 0;
  String _adminWorkCategoryFilter = 'All';
  final _minWithdrawController = TextEditingController();
  final _globalTimerController = TextEditingController();
  final _senderEmailController = TextEditingController();
  final _senderPasswordController = TextEditingController();
  final _versionCodeController = TextEditingController();
  final _versionNameController = TextEditingController();
  final _releaseNotesController = TextEditingController();
  final _tutorialTitleController =
      TextEditingController(text: 'কিভাবে কাজ করবেন?');
  final _tutorialUrlController = TextEditingController();
  final _telegramSupportController = TextEditingController();
  final _whatsappSupportController = TextEditingController();
  final _emailSupportController = TextEditingController();
  final _monetagLinkController =
      TextEditingController(text: 'https://uplcm.com/4/12343418');
  bool _monetagEnabled = true;
  bool _isSavingMonetag = false;
  bool _forceUpdate = false;
  bool _isPublishingUpdate = false;
  bool _isConfigLoading = false;
  bool _isUploadingTutorial = false;
  double _tutorialUploadProgress = 0.0;
  bool _isSavingTutorial = false;
  bool _isSavingChannels = false;

  @override
  void initState() {
    super.initState();
    final db = MockDatabase();
    _minWithdrawController.text = db.minWithdrawCoins.toString();
    _globalTimerController.text = db.adminGlobalTimer.toString();
    _loadSmtpConfig();
    _loadUpdateConfig();
    _loadTutorialConfig();
    _loadSupportChannels();
    _loadMonetagConfig();
  }

  void _loadSupportChannels() async {
    try {
      final channels = await SupportChannelsService.getChannels();
      _telegramSupportController.text = channels.telegram;
      _whatsappSupportController.text = channels.whatsapp;
      _emailSupportController.text = channels.email;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _saveSupportChannels() async {
    setState(() => _isSavingChannels = true);
    try {
      await SupportChannelsService.saveChannels(
        telegram: _telegramSupportController.text.trim().isEmpty
            ? '@SocialBoosterSupport'
            : _telegramSupportController.text.trim(),
        whatsapp: _whatsappSupportController.text.trim().isEmpty
            ? '+880 1700-000000'
            : _whatsappSupportController.text.trim(),
        email: _emailSupportController.text.trim().isEmpty
            ? 'support@socialbooster.com'
            : _emailSupportController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Support contact channels updated successfully!'),
            backgroundColor: AppTheme.secondary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update channels: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingChannels = false);
    }
  }

  void _loadMonetagConfig() async {
    try {
      final link = await MonetagService.getDirectLink();
      final enabled = await MonetagService.isEnabled();
      _monetagLinkController.text = link;
      if (mounted) setState(() => _monetagEnabled = enabled);
    } catch (_) {}
  }

  void _saveMonetagConfig() async {
    setState(() => _isSavingMonetag = true);
    try {
      await MonetagService.saveSettings(
        directLink: _monetagLinkController.text.trim(),
        enabled: _monetagEnabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Monetag ad settings updated successfully!'),
            backgroundColor: AppTheme.secondary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save Monetag settings: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingMonetag = false);
    }
  }

  void _loadTutorialConfig() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('work_tutorial')
          .get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data['videoUrl'] != null) {
          _tutorialUrlController.text = data['videoUrl'].toString();
        }
        if (data['title'] != null && data['title'].toString().isNotEmpty) {
          _tutorialTitleController.text = data['title'].toString();
        }
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  void _saveTutorialConfig() async {
    final url = _tutorialUrlController.text.trim();
    final title = _tutorialTitleController.text.trim().isEmpty
        ? 'কিভাবে কাজ করবেন?'
        : _tutorialTitleController.text.trim();

    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a Video URL or upload a video file.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSavingTutorial = true);
    try {
      await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('work_tutorial')
          .set({
        'videoUrl': url,
        'title': title,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Work tutorial video saved successfully!'),
            backgroundColor: AppTheme.secondary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save tutorial: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingTutorial = false);
    }
  }

  Future<void> _pickAndUploadTutorialVideo() async {
    final picker = ImagePicker();
    final file = await picker.pickVideo(source: ImageSource.gallery);
    if (file == null) return;

    final fileSize = await file.length();
    if (fileSize > 500 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Video file must be smaller than 500 MB.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    setState(() {
      _isUploadingTutorial = true;
      _tutorialUploadProgress = 0.0;
    });

    try {
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath =
          'course_videos/tutorial_${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final reference = FirebaseStorage.instance.ref(storagePath);
      final task = reference.putFile(
        File(file.path),
        SettableMetadata(contentType: file.mimeType ?? 'video/mp4'),
      );

      task.snapshotEvents.listen((snapshot) {
        if (!mounted || snapshot.totalBytes == 0) return;
        setState(() {
          _tutorialUploadProgress =
              snapshot.bytesTransferred / snapshot.totalBytes;
        });
      });

      await task;
      final downloadUrl = await reference.getDownloadURL();

      _tutorialUrlController.text = downloadUrl;

      // Automatically save to Firestore as well
      await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('work_tutorial')
          .set({
        'videoUrl': downloadUrl,
        'title': _tutorialTitleController.text.trim().isEmpty
            ? 'কিভাবে কাজ করবেন?'
            : _tutorialTitleController.text.trim(),
        'storagePath': storagePath,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Video uploaded and saved as Work Tutorial!'),
            backgroundColor: AppTheme.secondary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingTutorial = false;
        });
      }
    }
  }

  void _loadUpdateConfig() async {
    final info = await AppUpdateService().fetchUpdateInfo();
    _versionCodeController.text = info.latestBuildNumber.toString();
    _versionNameController.text = info.latestVersionName;
    _releaseNotesController.text = info.releaseNotes;
    if (mounted) {
      setState(() {
        _forceUpdate = info.forceUpdate;
      });
    }
  }

  void _publishUpdateConfig() async {
    final code = int.tryParse(_versionCodeController.text.trim()) ?? 5;
    final name = _versionNameController.text.trim().isEmpty
        ? '1.0.3'
        : _versionNameController.text.trim();
    final notes = _releaseNotesController.text.trim().isEmpty
        ? 'Performance improvements and bug fixes.'
        : _releaseNotesController.text.trim();

    setState(() => _isPublishingUpdate = true);
    try {
      await AppUpdateService().adminPublishUpdate(
        latestBuildNumber: code,
        latestVersionName: name,
        releaseNotes: notes,
        forceUpdate: _forceUpdate,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'In-App Update v$name (Build $code) published successfully!',
            ),
            backgroundColor: AppTheme.secondary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to publish update: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishingUpdate = false);
    }
  }

  void _loadSmtpConfig() async {
    _senderEmailController.text = EmailService.senderEmail;
    _senderPasswordController.text = EmailService.senderPassword;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('smtp')
          .get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data['senderEmail'] != null &&
            data['senderEmail'].toString().isNotEmpty) {
          _senderEmailController.text = data['senderEmail'] ?? '';
        }
        if (data['senderPassword'] != null &&
            data['senderPassword'].toString().isNotEmpty) {
          _senderPasswordController.text = data['senderPassword'] ?? '';
        }
      }
    } catch (e) {
      debugPrint("Error loading SMTP config: $e");
    }
  }

  @override
  void dispose() {
    _minWithdrawController.dispose();
    _globalTimerController.dispose();
    _senderEmailController.dispose();
    _senderPasswordController.dispose();
    _versionCodeController.dispose();
    _versionNameController.dispose();
    _releaseNotesController.dispose();
    _tutorialTitleController.dispose();
    _tutorialUrlController.dispose();
    _telegramSupportController.dispose();
    _whatsappSupportController.dispose();
    _emailSupportController.dispose();
    _monetagLinkController.dispose();
    super.dispose();
  }

  void _saveConfigs() async {
    setState(() {
      _isConfigLoading = true;
    });

    final minW = int.tryParse(_minWithdrawController.text.trim()) ?? 1000;
    final timer = int.tryParse(_globalTimerController.text.trim()) ?? 20;

    await MockDatabase().adminSetGlobalSettings(minW, timer);

    // Save SMTP credentials to Firestore
    try {
      final email = _senderEmailController.text.trim();
      final password = _senderPasswordController.text.trim();
      if (email.isNotEmpty && password.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('app_settings')
            .doc('smtp')
            .set({
              'senderEmail': email,
              'senderPassword': password,
              'senderName': 'Social Booster',
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
        EmailService.senderEmail = email;
        EmailService.senderPassword = password;
      }
    } catch (e) {
      debugPrint("Error saving SMTP config: $e");
    }

    setState(() {
      _isConfigLoading = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Global Admin & SMTP Settings Saved Successfully!'),
          backgroundColor: AppTheme.secondary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService().isAdminAccount) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin Portal')),
        body: const Center(child: Text('Admin access required.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Portal'),
        actions: [
          IconButton(
            tooltip: 'Upload Course',
            icon: const Icon(Icons.school, color: Color(0xFF9D84FF)),
            onPressed: () => _openCourseUploadScreen(),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await AuthService().logout();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/login',
                  (_) => false,
                );
              }
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: MockDatabase(),
        builder: (context, _) {
          final db = MockDatabase();

          // Pending campaigns
          final pendingCamps = db.campaigns
              .where((c) => c.status == 'pending')
              .toList();

          // Pending withdrawals
          final pendingWithdraws = db.transactions
              .where(
                (t) => t.type == 'withdraw_request' && t.status == 'pending',
              )
              .toList();

          return IndexedStack(
            index: _currentTabIndex,
            children: [
              // Tab 1: Campaigns Approval (Firestore)
              StreamBuilder<List<Campaign>>(
                stream: FirestoreService().getPendingCampaigns(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  final pendingCamps = snapshot.data ?? [];
                  return _buildCampaignsTab(context, pendingCamps);
                },
              ),

              StreamBuilder<List<Campaign>>(
                stream: FirestoreService().getActiveCampaigns(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  final allWorks = snapshot.data ?? [];
                  return _buildAppsWorkAdminTab(context, allWorks);
                },
              ),

              // Tab 2: Courses Management (Firestore)
              _buildCoursesAdminTab(context),

              // Tab 3: Withdrawals Approval (Firestore)
              StreamBuilder<QuerySnapshot>(
                stream: FirestoreService().getAllPendingWithdrawals(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  final docs = snapshot.data?.docs ?? [];
                  return _buildWithdrawalsTab(context, docs);
                },
              ),

              // Tab 4: Global System Settings
              _buildSettingsTab(context),

              // Tab 5: Support Tickets
              StreamBuilder<List<SupportTicket>>(
                stream: FirestoreService().getAllSupportTickets(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  final allTickets = snapshot.data ?? [];
                  return _buildSupportTab(context, allTickets);
                },
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentTabIndex,
        onTap: (index) {
          setState(() {
            _currentTabIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppTheme.cardBg,
        selectedItemColor: AppTheme.accent,
        unselectedItemColor: AppTheme.textSecondary,
        selectedFontSize: 11,
        unselectedFontSize: 10,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.campaign_outlined),
            activeIcon: Icon(Icons.campaign),
            label: 'Campaigns',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment_outlined),
            activeIcon: Icon(Icons.assignment),
            label: 'Works',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.school_outlined),
            activeIcon: Icon(Icons.school),
            label: 'Courses',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.payments_outlined),
            activeIcon: Icon(Icons.payments),
            label: 'Withdraws',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Config',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.support_agent_outlined),
            activeIcon: Icon(Icons.support_agent),
            label: 'Support',
          ),
        ],
      ),
    );
  }

  void _openCourseUploadScreen({DocumentSnapshot<Map<String, dynamic>>? existingDoc}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseUploadScreen(courseDoc: existingDoc),
      ),
    );
  }

  Widget _buildCoursesAdminTab(BuildContext context) {
    return CoursesAdminView(
      onAddCourse: () => _openCourseUploadScreen(),
      onEditCourse: (doc) => _openCourseUploadScreen(existingDoc: doc),
      onDeleteCourse: (doc) => confirmDeleteCourse(context, doc),
    );
  }

  IconData _getWorkIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('facebook')) return Icons.facebook;
    if (t.contains('youtube')) return Icons.play_circle_fill;
    if (t.contains('apps')) return Icons.apps;
    if (t.contains('website')) return Icons.language;
    if (t.contains('telegram')) return Icons.telegram;
    if (t.contains('instagram')) return Icons.camera_alt;
    if (t.contains('tiktok')) return Icons.music_note;
    return Icons.work_outline;
  }

  Color _getWorkColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('facebook')) return const Color(0xFF1877F2);
    if (t.contains('youtube')) return const Color(0xFFFF0000);
    if (t.contains('apps')) return Colors.green;
    if (t.contains('website')) return Colors.blueGrey;
    if (t.contains('telegram')) return const Color(0xFF0088cc);
    if (t.contains('instagram')) return const Color(0xFFE1306C);
    if (t.contains('tiktok')) return Colors.purpleAccent;
    return AppTheme.primaryLight;
  }

  Widget _buildAppsWorkAdminTab(BuildContext context, List<Campaign> works) {
    final filteredWorks = works.where((w) {
      if (_adminWorkCategoryFilter == 'All') return true;
      final typeLower = w.type.toLowerCase();
      final filterLower = _adminWorkCategoryFilter.toLowerCase();
      if (_adminWorkCategoryFilter == 'Others') {
        const known = [
          'apps',
          'facebook',
          'youtube',
          'website',
          'instagram',
          'telegram',
          'tiktok',
          'google',
          'review',
        ];
        return !known.any((k) => typeLower.contains(k));
      }
      return typeLower.contains(filterLower);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(
                    _adminWorkCategoryFilter == 'All' ||
                            _adminWorkCategoryFilter == 'Others'
                        ? 'Add Work / Campaign'
                        : 'Add $_adminWorkCategoryFilter Work',
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CreateCampaignScreen(
                        initialType: _adminWorkCategoryFilter == 'All' ||
                                _adminWorkCategoryFilter == 'Others'
                            ? null
                            : (_adminWorkCategoryFilter == 'Apps'
                                ? 'Apps Install'
                                : _adminWorkCategoryFilter),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              StreamBuilder<QuerySnapshot>(
                stream: FirestoreService().getAllPendingTaskAttempts(),
                builder: (context, snapshot) {
                  final pendingCount = snapshot.data?.docs.length ?? 0;
                  return Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              _adminWorkCategoryFilter == 'All'
                                  ? 'Active Works (${works.length})'
                                  : 'Active (${filteredWorks.length}/${works.length})',
                            ),
                          ),
                          selected: _appsWorkSubTab == 0,
                          onSelected: (val) {
                            if (val) setState(() => _appsWorkSubTab = 0);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('Pending Proofs'),
                                if (pendingCount > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.accent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$pendingCount',
                                      style: const TextStyle(
                                        color: Colors.black,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          selected: _appsWorkSubTab == 1,
                          onSelected: (val) {
                            if (val) setState(() => _appsWorkSubTab = 1);
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (_appsWorkSubTab == 0) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'All',
                      'Apps',
                      'Facebook',
                      'YouTube',
                      'Website',
                      'Instagram',
                      'Telegram',
                      'TikTok',
                      'Others',
                    ].map((cat) {
                      final isSelected = _adminWorkCategoryFilter == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(cat),
                          selected: isSelected,
                          selectedColor: AppTheme.accent.withOpacity(0.3),
                          checkmarkColor: AppTheme.accent,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? Colors.white
                                : AppTheme.textSecondary,
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _adminWorkCategoryFilter = cat;
                            });
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: _appsWorkSubTab == 0
              ? (filteredWorks.isEmpty
                  ? Center(
                      child: Text(
                        'No active ${_adminWorkCategoryFilter == "All" ? "works" : "$_adminWorkCategoryFilter works"} yet.',
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filteredWorks.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final work = filteredWorks[index];
                        final remaining =
                            (work.totalWorkers - work.completedWorkers).clamp(
                              0,
                              work.totalWorkers,
                            );
                        final color = _getWorkColor(work.type);
                        final icon = _getWorkIcon(work.type);
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: color.withOpacity(0.15),
                              child: Icon(icon, color: color),
                            ),
                            title: Text(
                              work.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${work.type} · $remaining/${work.totalWorkers} available · ${work.rewardCoin} coins',
                            ),
                            trailing: IconButton(
                              tooltip: 'Delete work',
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.redAccent,
                              ),
                              onPressed: () async {
                                await FirestoreService().deleteCampaign(work.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Campaign deleted successfully'),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        );
                      },
                    ))
              : StreamBuilder<QuerySnapshot>(
                  stream: FirestoreService().getAllPendingTaskAttempts(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snapshot.data?.docs ?? [];
                    if (docs.isEmpty) {
                      return const Center(
                        child: Text('No pending proofs to review.'),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: docs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        final data = doc.data() as Map<String, dynamic>;
                        final workerEmail =
                            data['workerEmail']?.toString() ?? 'User';
                        final campaignTitle =
                            data['campaignTitle']?.toString() ?? 'Apps Work';
                        final reward = data['earnedCoin']?.toString() ?? '0.3';
                        final proof = data['proof']?.toString() ?? '';
                        final screenshotUrl = data['screenshotUrl']?.toString();

                        DateTime? payoutAt;
                        if (data['payoutAt'] is Timestamp) {
                          payoutAt = (data['payoutAt'] as Timestamp).toDate();
                        }
                        int hoursLeft = 24;
                        if (payoutAt != null) {
                          final diff = payoutAt.difference(DateTime.now());
                          hoursLeft = diff.isNegative ? 0 : diff.inHours;
                        }

                        return Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: AppTheme.border),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        workerEmail,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.accent.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '+$reward Cent',
                                        style: const TextStyle(
                                          color: AppTheme.accent,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  campaignTitle,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                                if (proof.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Proof info: $proof',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.timer_outlined,
                                      size: 14,
                                      color: AppTheme.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      hoursLeft > 0
                                          ? '24h auto-approve: in $hoursLeft hours'
                                          : 'Ready for auto-approve',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.accent,
                                      ),
                                    ),
                                  ],
                                ),
                                if (screenshotUrl != null &&
                                    screenshotUrl.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  InkWell(
                                    onTap: () {
                                      showDialog(
                                        context: context,
                                        builder: (context) => Dialog(
                                          backgroundColor: Colors.transparent,
                                          child: Stack(
                                            alignment: Alignment.topRight,
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                child: Image.network(
                                                  screenshotUrl,
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const CircleAvatar(
                                                  backgroundColor:
                                                      Colors.black87,
                                                  child: Icon(
                                                    Icons.close,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                onPressed: () =>
                                                    Navigator.pop(context),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Stack(
                                        alignment: Alignment.bottomRight,
                                        children: [
                                          Image.network(
                                            screenshotUrl,
                                            height: 120,
                                            width: double.infinity,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(Icons.broken_image),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            color: Colors.black54,
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.zoom_in,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Tap to view',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        icon: const Icon(
                                          Icons.close,
                                          size: 16,
                                          color: Colors.redAccent,
                                        ),
                                        label: const Text(
                                          'Reject',
                                          style: TextStyle(
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          side: const BorderSide(
                                            color: Colors.redAccent,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: () async {
                                          final reasonController =
                                              TextEditingController(
                                                text: 'Proof not valid',
                                              );
                                          final confirmed =
                                              await showDialog<bool>(
                                                context: context,
                                                builder: (ctx) => AlertDialog(
                                                  title: const Text(
                                                    'Reject Proof',
                                                  ),
                                                  content: TextField(
                                                    controller:
                                                        reasonController,
                                                    decoration:
                                                        const InputDecoration(
                                                          labelText:
                                                              'Reason for rejection',
                                                        ),
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            ctx,
                                                            false,
                                                          ),
                                                      child: const Text(
                                                        'Cancel',
                                                      ),
                                                    ),
                                                    ElevatedButton(
                                                      style:
                                                          ElevatedButton.styleFrom(
                                                            backgroundColor:
                                                                Colors
                                                                    .redAccent,
                                                          ),
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            ctx,
                                                            true,
                                                          ),
                                                      child: const Text(
                                                        'Reject',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                          if (confirmed == true) {
                                            await FirestoreService()
                                                .rejectTaskAttempt(
                                                  doc.id,
                                                  reasonController.text.trim(),
                                                );
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        icon: const Icon(Icons.check, size: 16),
                                        label: const Text('Approve Now'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.secondary,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: () async {
                                          await FirestoreService()
                                              .approveTaskAttempt(doc.id);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Task proof approved and reward paid!',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCampaignsTab(BuildContext context, List<Campaign> list) {
    if (list.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: AppTheme.secondary,
            ),
            SizedBox(height: 16),
            Text(
              'No pending campaigns for review',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final camp = list[index];
        final budget = camp.rewardCoin * camp.totalWorkers;

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      camp.type,
                      style: const TextStyle(
                        color: AppTheme.primaryLight,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  FutureBuilder<AppUser?>(
                    future: AuthService().getUserById(camp.createdBy),
                    builder: (context, snapshot) {
                      String emailText = 'Loading...';
                      String actualEmail = 'Unknown';

                      if (snapshot.hasData && snapshot.data != null) {
                        actualEmail = snapshot.data!.email;
                        emailText = 'By: $actualEmail';
                      } else if (snapshot.hasError ||
                          snapshot.connectionState == ConnectionState.done) {
                        emailText = 'ID: ${camp.createdBy}';
                      }

                      return Flexible(
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AdminUserCampaignsScreen(
                                  userId: camp.createdBy,
                                  userEmail: actualEmail,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.0),
                            child: Text(
                              emailText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.underline,
                                decorationColor: AppTheme.accent,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                camp.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                camp.link,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.primaryLight,
                ),
              ),
              const Divider(height: 24, color: AppTheme.border),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Reward: ${camp.rewardCoin} c',
                    style: const TextStyle(
                      color: AppTheme.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('Workers: ${camp.totalWorkers}'),
                  Text(
                    'Budget: $budget c',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        await FirestoreService().adminRejectCampaign(
                          camp.id,
                          camp.createdBy,
                          camp.title,
                          budget,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Campaign rejected & coins refunded',
                              ),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Reject',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        await FirestoreService().adminApproveCampaign(
                          camp.id,
                          camp.createdBy,
                          camp.title,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Campaign approved & activated!'),
                              backgroundColor: AppTheme.secondary,
                            ),
                          );
                        }
                      },
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWithdrawalsTab(
    BuildContext context,
    List<QueryDocumentSnapshot> list,
  ) {
    if (list.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.done_all, size: 64, color: AppTheme.secondary),
            SizedBox(height: 16),
            Text(
              'No pending withdrawal requests',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final doc = list[index];
        final data = doc.data() as Map<String, dynamic>;
        final method = data['method']?.toString() ?? 'bKash';
        final amount = (data['amount'] is num)
            ? (data['amount'] as num).toInt()
            : (int.tryParse(data['amount']?.toString() ?? '0') ?? 0);
        final account = data['accountDetails']?.toString() ?? '';
        final userId = data['userId']?.toString() ?? '';
        final userName = data['userName']?.toString() ?? '';
        final userEmail = data['userEmail']?.toString() ?? '';
        final telegramUsername =
            data['telegramUsername']?.toString() ?? 'Not provided';
        final telegramProofDetails =
            data['telegramProofDetails']?.toString() ??
            'No Telegram proof details';

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Method: $method',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppTheme.accent,
                    ),
                  ),
                  Text(
                    'Coins: $amount',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Destination Account: $account',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'User: $userName ($userEmail)',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Telegram: $telegramUsername',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Proof: $telegramProofDetails',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const Divider(height: 24, color: AppTheme.border),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        await FirestoreService().adminRejectWithdrawal(
                          doc.id,
                          userId,
                          amount,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Withdrawal rejected & coins refunded',
                              ),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Reject',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        await FirestoreService().adminApproveWithdrawal(
                          doc.id,
                          userId,
                          amount,
                          method,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Withdrawal payout marked as approved!',
                              ),
                              backgroundColor: AppTheme.secondary,
                            ),
                          );
                        }
                      },
                      child: const Text('Approve payout'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSettingsTab(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Global System Thresholds',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _minWithdrawController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Minimum Coin Withdrawal limit',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _globalTimerController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Default Stay Timer (Seconds)',
              prefixIcon: Icon(Icons.timer_outlined),
            ),
          ),
          const SizedBox(height: 28),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.mark_email_read, color: AppTheme.primaryLight),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Gmail SMTP Settings (OTP Delivery)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Configure your Gmail and 16-character Google App Password to automatically send 6-digit OTPs directly to users.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _senderEmailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Sender Gmail Address',
              hintText: 'e.g. yourbrand@gmail.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _senderPasswordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Google App Password (16-digits)',
              hintText: 'xxxx xxxx xxxx xxxx',
              prefixIcon: Icon(Icons.key_outlined),
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _isConfigLoading ? null : _saveConfigs,
            child: _isConfigLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save Parameters & SMTP Config'),
          ),
          const SizedBox(height: 36),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.monetization_on_outlined, color: Color(0xFF38BDF8)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Monetag Ads Control (Direct Link)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Configure your Monetag Direct Link for high CPM in-app ads, fallback banner, and rewarded tasks.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _monetagLinkController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Monetag Direct Link URL',
              hintText: 'https://uplcm.com/4/12343418',
              prefixIcon: Icon(Icons.link_outlined),
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Enable Monetag Ads in App'),
            subtitle: const Text('Show Monetag ads across tasks and banners'),
            value: _monetagEnabled,
            activeColor: const Color(0xFF38BDF8),
            onChanged: (val) => setState(() => _monetagEnabled = val),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isSavingMonetag ? null : _saveMonetagConfig,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
            ),
            child: _isSavingMonetag
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save Monetag Settings'),
          ),
          const SizedBox(height: 36),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.system_update_rounded, color: AppTheme.primaryLight),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'In-App Version & Update Control',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'When you publish a new build on Google Play Console, update these values. Active users will immediately see an in-app popup prompt to update!',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _versionCodeController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Latest Build Number',
                    hintText: 'e.g. 4',
                    prefixIcon: Icon(Icons.numbers_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _versionNameController,
                  decoration: const InputDecoration(
                    labelText: 'Version Name',
                    hintText: 'e.g. 1.0.3',
                    prefixIcon: Icon(Icons.info_outline),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _releaseNotesController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'What\'s New (Release Notes)',
              hintText: 'Describe new features or bug fixes...',
              prefixIcon: Icon(Icons.notes_outlined),
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Force Update (Mandatory)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: const Text(
              'Users must update before using the app',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _forceUpdate,
            activeColor: AppTheme.primaryLight,
            onChanged: (val) => setState(() => _forceUpdate = val),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            onPressed: _isPublishingUpdate ? null : _publishUpdateConfig,
            icon: _isPublishingUpdate
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
            label: const Text('Broadcast Update to All Users'),
          ),
          const SizedBox(height: 36),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2E1B5B), Color(0xFF1B143A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF6B48FF).withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.school, color: Color(0xFF9D84FF), size: 26),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Video Course Management (কোর্স আপলোড ও পরিচালনা)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'অ্যাপের ভিডিও কোর্স তৈরি, নতুন কোর্স আপলোড এবং বিদ্যমান কোর্সগুলো এডিট বা ডিলিট করতে এখানে ক্লিক করুন।',
                  style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF6B48FF),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _openCourseUploadScreen(),
                        icon: const Icon(Icons.add_circle, size: 18),
                        label: const Text('নতুন কোর্স আপলোড করুন'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF6B48FF)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onPressed: () => setState(() => _currentTabIndex = 2),
                      icon: const Icon(Icons.list_alt, size: 18),
                      label: const Text('কোর্স লিস্ট'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 36),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF16A34A).withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.add_to_drive, color: Color(0xFF16A34A), size: 24),
                    SizedBox(width: 8),
                    Icon(Icons.play_circle_fill, color: Colors.redAccent, size: 24),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Work Tutorial Video (Google Drive / YouTube)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'কাজের টিউটোরিয়াল ভিডিওর জন্য এখানে আপনার Google Drive বা YouTube লিংক সেট করুন। ইউজাররা অ্যাপের ভেতরেই সরাসরি ভিডিওটি দেখতে পারবে।',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _tutorialTitleController,
                  decoration: const InputDecoration(
                    labelText: 'Tutorial Title (ভিডিও শিরোনাম)',
                    hintText: 'e.g. কিভাবে কাজ করবেন?',
                    prefixIcon: Icon(Icons.title),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _tutorialUrlController,
                  keyboardType: TextInputType.url,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Google Drive / YouTube Link (ভিডিও লিংক)',
                    hintText: 'https://drive.google.com/file/d/.../view?usp=sharing',
                    prefixIcon: const Icon(Icons.link),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.content_paste, color: AppTheme.accent),
                      tooltip: 'Paste from clipboard',
                      onPressed: () async {
                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                        if (data?.text != null && data!.text!.isNotEmpty) {
                          setState(() => _tutorialUrlController.text = data.text!.trim());
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_tutorialUrlController.text.contains('drive.google.com') ||
                    _tutorialUrlController.text.contains('/file/d/')) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 16),
                        SizedBox(width: 6),
                        Text(
                          '✅ Google Drive Video Link Detected (অ্যাপে সরাসরি চলবে)',
                          style: TextStyle(
                            color: Color(0xFF16A34A),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else if (_tutorialUrlController.text.contains('youtu')) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: Colors.redAccent, size: 16),
                        SizedBox(width: 6),
                        Text(
                          '✅ YouTube Video Link Detected (অ্যাপে সরাসরি চলবে)',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline, size: 16, color: AppTheme.accent),
                          SizedBox(width: 6),
                          Text(
                            'Google Drive লিংক দেওয়ার সহজ নিয়ম:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppTheme.accent,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      Text(
                        '১. Google Drive এ আপনার কাজের ভিডিওটি আপলোড করুন।\n'
                        '২. ভিডিওর Share মেনুতে গিয়ে General access এ "Anyone with the link" (Viewer) সেট করুন।\n'
                        '৩. লিংক কপি করে উপরের বক্সে পেস্ট করুন এবং "Save Video Link" বাটনে চাপুন।\n'
                        'ইউজাররা অ্যাপের ভেতরেই সরাসরি ড্রাইভ ভিডিও প্লে করতে পারবে।',
                        style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, height: 1.45),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_isUploadingTutorial) ...[
                  LinearProgressIndicator(
                    value: _tutorialUploadProgress > 0 ? _tutorialUploadProgress : null,
                    backgroundColor: AppTheme.border,
                    color: Colors.redAccent,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Uploading video... ${(_tutorialUploadProgress * 100).toStringAsFixed(0)}%',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: (_isSavingTutorial || _isUploadingTutorial)
                            ? null
                            : _saveTutorialConfig,
                        icon: _isSavingTutorial
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_rounded, size: 18),
                        label: Text(
                          _isSavingTutorial ? 'Saving...' : 'Save Video Link (সেভ করুন)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    if (_tutorialUrlController.text.trim().isNotEmpty) ...[
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accent,
                          side: const BorderSide(color: AppTheme.accent),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                        onPressed: () {
                          final url = _tutorialUrlController.text.trim();
                          if (url.isNotEmpty) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TutorialVideoScreen(
                                  videoUrl: url,
                                  title: _tutorialTitleController.text.trim().isEmpty
                                      ? 'কীভাবে কাজ করবেন?'
                                      : _tutorialTitleController.text.trim(),
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.play_circle_fill, size: 18),
                        label: const Text('Preview'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _isUploadingTutorial ? null : _pickAndUploadTutorialVideo,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Upload directly from Gallery (ঐচ্ছিক)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 36),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 16),
          // Direct Contact & Support Channels Settings
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF6B48FF).withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.headset_mic_rounded, color: Color(0xFF9D84FF), size: 24),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Direct Contact Channels (সাপোর্ট চ্যানেল ও নম্বর)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'অ্যাপের "Support & Help Desk" পেজে ইউজারদের জন্য সরাসরি যোগাযোগ চ্যানেল (Telegram, WhatsApp ও Email) এখান থেকে পরিবর্তন করুন।',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 16),
                // Telegram
                TextFormField(
                  controller: _telegramSupportController,
                  decoration: const InputDecoration(
                    labelText: 'Telegram Support Username / Link',
                    hintText: 'e.g. @SocialBoosterSupport or https://t.me/onlineuddegta',
                    prefixIcon: Icon(Icons.send_rounded, color: Colors.blueAccent),
                  ),
                ),
                const SizedBox(height: 14),
                // WhatsApp
                TextFormField(
                  controller: _whatsappSupportController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp Chat Number',
                    hintText: 'e.g. +880 1700-000000',
                    prefixIcon: Icon(Icons.phone_android_outlined, color: Colors.green),
                  ),
                ),
                const SizedBox(height: 14),
                // Email
                TextFormField(
                  controller: _emailSupportController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Official Support Email',
                    hintText: 'e.g. support@socialbooster.com',
                    prefixIcon: Icon(Icons.email_outlined, color: AppTheme.accent),
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6B48FF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _isSavingChannels ? null : _saveSupportChannels,
                  icon: _isSavingChannels
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    _isSavingChannels ? 'Saving...' : 'Save Support Channels (সেভ করুন)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSupportTab(
    BuildContext context,
    List<SupportTicket> allTickets,
  ) {
    final pending = allTickets.where((t) => t.status == 'pending').toList();
    final resolved = allTickets.where((t) => t.status == 'resolved').toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.contact_support_rounded, color: AppTheme.primaryLight, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Support Channels: Telegram, WhatsApp, Email',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() => _currentTabIndex = 4);
                },
                icon: const Icon(Icons.edit, size: 14),
                label: const Text('Edit', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        if (pending.isEmpty && resolved.isEmpty) ...[
          const SizedBox(height: 60),
          const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.mark_chat_read_outlined,
                  size: 64,
                  color: AppTheme.secondary,
                ),
                SizedBox(height: 16),
                Text(
                  'All clear! No support tickets.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ],
        if (pending.isNotEmpty) ...[
          const Text(
            'Pending Tickets',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.amber,
            ),
          ),
          const SizedBox(height: 12),
          ...pending.map((t) => _buildTicketAdminCard(context, t)),
          const SizedBox(height: 24),
        ],
        if (resolved.isNotEmpty) ...[
          const Text(
            'Resolved Tickets',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppTheme.secondary,
            ),
          ),
          const SizedBox(height: 12),
          ...resolved.map((t) => _buildTicketAdminCard(context, t)),
        ],
      ],
    );
  }

  Widget _buildTicketAdminCard(BuildContext context, SupportTicket ticket) {
    final isPending = ticket.status == 'pending';
    final replyController = TextEditingController();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppTheme.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isPending
                      ? Colors.amber.withOpacity(0.15)
                      : AppTheme.secondary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ticket.status.toUpperCase(),
                  style: TextStyle(
                    color: isPending ? Colors.amber : AppTheme.secondary,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${ticket.createdAt.day}/${ticket.createdAt.month} ${ticket.createdAt.hour}:${ticket.createdAt.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ticket.subject,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'By: ${ticket.userName} (${ticket.userEmail})',
                  style: const TextStyle(
                    color: AppTheme.primaryLight,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1, color: AppTheme.border),
                  const SizedBox(height: 12),
                  const Text(
                    'Message Detail:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ticket.message,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  if (ticket.reply != null) ...[
                    const SizedBox(height: 16),
                    const Divider(height: 1, color: AppTheme.border),
                    const SizedBox(height: 12),
                    const Text(
                      'Your Reply:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: AppTheme.secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ticket.reply!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.redAccent,
                        ),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              backgroundColor: AppTheme.cardBg,
                              title: const Text('Delete Ticket'),
                              content: const Text(
                                'Are you sure you want to delete this ticket?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await FirestoreService().adminDeleteTicket(
                                      ticket.id,
                                    );
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                    }
                                  },
                                  child: const Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      if (isPending) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.reply, size: 16),
                          label: const Text(
                            'Reply',
                            style: TextStyle(fontSize: 12),
                          ),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                backgroundColor: AppTheme.cardBg,
                                title: Text('Reply to: ${ticket.subject}'),
                                content: TextFormField(
                                  controller: replyController,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    hintText: 'Type your reply here...',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      if (replyController.text
                                          .trim()
                                          .isNotEmpty) {
                                        FirestoreService().adminReplyTicket(
                                          ticket.id,
                                          replyController.text.trim(),
                                        );
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Reply sent successfully!',
                                            ),
                                            backgroundColor: AppTheme.secondary,
                                          ),
                                        );
                                      }
                                    },
                                    child: const Text(
                                      'Send Reply',
                                      style: TextStyle(
                                        color: AppTheme.secondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminUserCampaignsScreen extends StatelessWidget {
  final String userId;
  final String userEmail;

  const AdminUserCampaignsScreen({
    super.key,
    required this.userId,
    required this.userEmail,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Campaigns: $userEmail')),
      body: StreamBuilder<List<Campaign>>(
        stream: FirestoreService().getUserCampaigns(userId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Error: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            );
          }

          final campaigns = snapshot.data ?? [];
          if (campaigns.isEmpty) {
            return const Center(
              child: Text(
                'No campaigns found for this user.',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: campaigns.length,
            itemBuilder: (context, index) {
              final camp = campaigns[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          camp.type,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryLight,
                          ),
                        ),
                        Text(
                          'Status: ${camp.status.toUpperCase()}',
                          style: TextStyle(
                            color: camp.status == 'active'
                                ? Colors.green
                                : (camp.status == 'pending'
                                      ? Colors.amber
                                      : Colors.red),
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      camp.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reward: ${camp.rewardCoin} Coins | Stay: ${camp.stayTime}s',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
