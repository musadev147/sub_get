import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sub_get/mock_database.dart' hide AppUser;
import 'package:sub_get/theme.dart';
import 'package:sub_get/services/firestore_service.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/screens/webview_task_screen.dart';
import 'package:sub_get/screens/courses_screen.dart';
import 'package:sub_get/screens/apps_screen.dart';
import 'package:sub_get/screens/telegram_screen.dart';
import 'package:sub_get/screens/tutorial_video_screen.dart';
import 'package:sub_get/widgets/admob_banner.dart';
import 'package:sub_get/services/monetag_service.dart';

class CategoryItem {
  final String name;
  final String dbType;
  final IconData icon;
  final Color color;

  CategoryItem(this.name, this.dbType, this.icon, this.color);
}

final List<CategoryItem> staticCategories = [
  CategoryItem(
    'Facebook Work',
    'Facebook',
    Icons.facebook,
    const Color(0xFF1877F2),
  ),
  CategoryItem('Apps Work', 'Apps', Icons.apps, Colors.green),
  CategoryItem('Courses', 'Courses', Icons.school, Colors.deepPurpleAccent),
  CategoryItem('Website Work', 'Website', Icons.language, Colors.blueGrey),
  CategoryItem(
    'YouTube Work',
    'YouTube',
    Icons.play_circle_fill,
    const Color(0xFFFF0000),
  ),
  CategoryItem(
    'Instagram Work',
    'Instagram',
    Icons.camera_alt,
    const Color(0xFFE1306C),
  ),
  CategoryItem('TikTok Work', 'TikTok', Icons.music_note, Colors.black),
  CategoryItem(
    'Telegram Work',
    'Telegram',
    Icons.telegram,
    const Color(0xFF0088cc),
  ),
  CategoryItem('Admin Work', 'Admin', Icons.admin_panel_settings, Colors.blue),
  CategoryItem('Google Work', 'Google', Icons.search, Colors.blueAccent),
  CategoryItem('Product Review', 'Review', Icons.rate_review, Colors.orange),
  CategoryItem(
    'YouTube Watch',
    'Watchtime',
    Icons.access_time,
    Colors.redAccent,
  ),
  CategoryItem('Help and Earn', 'Help', Icons.help, Colors.teal),
  CategoryItem('Sell', 'Sell', Icons.sell, Colors.red),
];

class WorkTab extends StatefulWidget {
  const WorkTab({super.key});

  @override
  State<WorkTab> createState() => _WorkTabState();
}

class _WorkTabState extends State<WorkTab> {
  String _selectedFilter = 'All';
  final FirestoreService _firestoreService = FirestoreService();

  @override
  void initState() {
    super.initState();
    _firestoreService.seedDummyCampaignsIfEmpty();
  }

  IconData _getIconForType(String type) {
    if (type.contains('Facebook')) return Icons.facebook;
    if (type.contains('YouTube')) return Icons.play_circle_fill;
    return Icons.language;
  }

  Color _getColorForType(String type) {
    if (type.contains('Facebook')) return const Color(0xFF1877F2);
    if (type.contains('YouTube')) return const Color(0xFFFF0000);
    return AppTheme.secondary;
  }

  Widget _buildHowToWorkBanner(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('app_settings')
          .doc('work_tutorial')
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final videoUrl = data?['videoUrl']?.toString().trim() ?? '';
        final title = (data?['title']?.toString().trim().isNotEmpty ?? false)
            ? data!['title'].toString().trim()
            : 'কিভাবে কাজ করবেন?';

        return Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE11D48), Color(0xFF9F1239)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFE11D48).withOpacity(0.35),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                if (videoUrl.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'এডমিন এখনও টিউটোরিয়াল ভিডিও যুক্ত করেননি। শীঘ্রই ভিডিও দেওয়া হবে।',
                      ),
                      backgroundColor: Colors.amber,
                    ),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TutorialVideoScreen(
                      videoUrl: videoUrl,
                      title: title,
                    ),
                  ),
                );
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white24,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'কাজ শুরুর আগে ভিডিওটি দেখে নিন',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'ভিডিও দেখুন',
                            style: TextStyle(
                              color: Color(0xFFBE123C),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.play_circle_fill,
                            size: 13,
                            color: Color(0xFFBE123C),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: AuthService().getUserStream(),
      builder: (context, userSnapshot) {
        final user = userSnapshot.data;
        if (user == null)
          return const Center(child: CircularProgressIndicator());

        return StreamBuilder<List<String>>(
          stream: _firestoreService.getCompletedTaskIds(user.id),
          builder: (context, completedSnapshot) {
            final completedTaskIds = completedSnapshot.data ?? [];

            return StreamBuilder<List<Campaign>>(
              stream: _firestoreService.getActiveCampaigns(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.primaryLight,
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final campaigns = snapshot.data ?? [];

                // Calculate available counts per static category type
                final Map<String, int> categoryCounts = {};
                for (var cat in staticCategories) {
                  categoryCounts[cat.dbType] = 0;
                }

                final isAdmin = AuthService().isAdminAccount ||
                    user.email.trim().toLowerCase() == 'admin@admin.com';

                for (var c in campaigns) {
                  if (c.completedWorkers >= c.totalWorkers) continue;
                  if (c.createdBy == user.id && !isAdmin) continue;
                  if (completedTaskIds.contains(c.id) && !isAdmin) continue;

                  bool matched = false;
                  for (var cat in staticCategories) {
                    final ct = c.type.toLowerCase();
                    final catLower = cat.dbType.toLowerCase();
                    bool isMatch = false;
                    if (catLower == 'watchtime' || catLower == 'watch') {
                      isMatch = ct.contains('watch');
                    } else {
                      isMatch = ct.contains(catLower);
                    }
                    if (isMatch) {
                      categoryCounts[cat.dbType] =
                          (categoryCounts[cat.dbType] ?? 0) + 1;
                      matched = true;
                      break;
                    }
                  }
                  if (!matched) {
                    // fallback or generic category if needed
                  }
                }

                final activeCampaigns = campaigns.where((c) {
                  if (c.completedWorkers >= c.totalWorkers) return false;
                  if (c.createdBy == user.id && !isAdmin) return false;
                  if (completedTaskIds.contains(c.id) && !isAdmin) return false;

                  if (_selectedFilter != 'All') {
                    final ct = c.type.toLowerCase();
                    final filterLower = _selectedFilter.toLowerCase();
                    if (filterLower == 'watchtime' || filterLower == 'watch') {
                      if (!ct.contains('watch')) return false;
                    } else if (!ct.contains(filterLower)) {
                      return false;
                    }
                  }

                  return true;
                }).toList();

                return Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _selectedFilter == 'All'
                            ? _buildCategoriesGrid(categoryCounts)
                            : _buildTaskList(activeCampaigns),
                      ),
                    ),
                    const AdMobBanner(),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildCategoriesGrid(Map<String, int> counts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        _buildHowToWorkBanner(context),
        const SizedBox(height: 12),
        // Monetag Sponsored Bonus Banner
        InkWell(
          onTap: () => MonetagService.openDirectLink(context: context),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0369A1), Color(0xFF0C4A6E)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF38BDF8).withOpacity(0.4),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8).withOpacity(0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Colors.amberAccent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'স্পন্সর বোনাস অফার (Claim Bonus)',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'অফারটি দেখে বোনাস কয়েন জিতে নিন',
                        style: TextStyle(
                          color: Color(0xFFE0F2FE),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'ক্লেইম',
                    style: TextStyle(
                      color: Color(0xFF0369A1),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Text(
              'Select a Category',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.8,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: staticCategories.length,
            itemBuilder: (context, index) {
              final cat = staticCategories[index];
              final count = counts[cat.dbType] ?? 0;
              return InkWell(
                onTap: () {
                  if (cat.dbType == 'Courses' || cat.dbType == 'Telegram') {
                    final screen = cat.dbType == 'Courses'
                        ? const CoursesScreen()
                        : const TelegramScreen();
                    Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => screen));
                    return;
                  }
                  setState(() {
                    _selectedFilter = cat.dbType;
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.withOpacity(0.2)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cat.color.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(cat.icon, color: cat.color, size: 32),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        cat.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        maxLines: 2,
                      ),
                      if (cat.dbType != 'Courses') ...[
                        const SizedBox(height: 4),
                        Text(
                          '$count available',
                          style: const TextStyle(
                            color: Color(0xFF475569),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTaskList(List<Campaign> activeCampaigns) {
    if (_selectedFilter == 'Apps') {
      return _buildAppsWorkList(activeCampaigns);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                setState(() {
                  _selectedFilter = 'All';
                });
              },
            ),
            Text(
              '$_selectedFilter Works',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (activeCampaigns.isNotEmpty)
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => WebviewTaskScreen(
                        campaign: activeCampaigns[0],
                        autoPlayCampaigns: activeCampaigns,
                        autoPlayIndex: 0,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.play_arrow, size: 20),
                label: const Text(
                  'Auto Work',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: activeCampaigns.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.done_all_rounded,
                        size: 64,
                        color: AppTheme.textSecondary.withOpacity(0.5),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No tasks available!',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Check back later',
                        style: TextStyle(color: AppTheme.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: activeCampaigns.length,
                  itemBuilder: (context, index) {
                    final campaign = activeCampaigns[index];
                    final color = _getColorForType(campaign.type);
                    final icon = _getIconForType(campaign.type);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppTheme.cardGradient,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.border, width: 1),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: color.withOpacity(0.3),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(icon, color: color, size: 32),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    campaign.type,
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  campaign.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.monetization_on,
                                          color: AppTheme.accent,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '+${campaign.rewardCoin} Cent',
                                          style: const TextStyle(
                                            color: AppTheme.accent,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.timer,
                                          color: AppTheme.textSecondary,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${campaign.stayTime}s required',
                                          style: const TextStyle(
                                            color: AppTheme.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pushNamed(
                                context,
                                '/task_details',
                                arguments: campaign,
                              );
                            },
                            child: const Text('Start'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAppsWorkList(List<Campaign> campaigns) {
    const appGreen = Color(0xFF16A34A);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            IconButton(
              onPressed: () => setState(() => _selectedFilter = 'All'),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const Expanded(
              child: Text(
                'Apps Work',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: 'Browse app downloads',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AppsScreen()),
              ),
              icon: const Icon(Icons.download_rounded, color: appGreen),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Text(
            'Choose a work type, then open a specific work',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
          ),
        ),
        Expanded(
          child: campaigns.isEmpty
              ? const Center(child: Text('No app works available right now.'))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: campaigns.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final campaign = campaigns[index];
                    final remaining =
                        (campaign.totalWorkers - campaign.completedWorkers)
                            .clamp(0, campaign.totalWorkers);
                    return Material(
                      color: AppTheme.cardBg,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.pushNamed(
                          context,
                          '/task_details',
                          arguments: campaign,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: appGreen.withOpacity(0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: appGreen.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(
                                  Icons.apps_rounded,
                                  color: appGreen,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      campaign.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.people_alt_rounded,
                                          size: 17,
                                          color: appGreen,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          '$remaining works available',
                                          style: const TextStyle(
                                            color: appGreen,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: appGreen.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        '৳ ${campaign.rewardCoin.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: appGreen,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppTheme.textSecondary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
