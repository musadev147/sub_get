import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sub_get/services/firestore_service.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/services/monetag_service.dart';
import 'package:sub_get/widgets/admob_banner.dart';
import 'package:sub_get/theme.dart';

class _HistoryItem {
  final bool isTask;
  final DateTime date;
  final Map<String, dynamic> data;

  _HistoryItem({
    required this.isTask,
    required this.date,
    required this.data,
  });
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  // 0: All Activity, 1: Task Rewards, 2: Withdrawals
  int _selectedTab = 0;

  String _formatCoins(double val) {
    if (val == val.truncateToDouble()) {
      return val.toStringAsFixed(1);
    }
    return val.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: AuthService().getUserStream(),
      builder: (context, userSnapshot) {
        if (userSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = userSnapshot.data;
        if (user == null) return const SizedBox.shrink();

        // Automatically settle any pending task rewards whose 5-7 days hold has elapsed
        FirestoreService().settleDueTaskRewards(user.id);

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);

        return StreamBuilder<QuerySnapshot>(
          stream: FirestoreService().getUserTaskAttempts(user.id),
          builder: (context, attemptsSnapshot) {
            return StreamBuilder<QuerySnapshot>(
              stream: FirestoreService().getUserWithdrawals(user.id),
              builder: (context, withdrawalsSnapshot) {
                double todayEarn = 0.0;
                double totalEarn = 0.0;
                double pendingEarn = 0.0;

                final taskDocs = attemptsSnapshot.data?.docs ?? [];
                final withdrawalDocs = withdrawalsSnapshot.data?.docs ?? [];

                final List<_HistoryItem> allItems = [];

                // Process task attempts
                for (var doc in taskDocs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final earned = (data['earnedCoin'] is num)
                      ? (data['earnedCoin'] as num).toDouble()
                      : (double.tryParse(data['earnedCoin']?.toString() ?? '0.3') ?? 0.3);

                  final status = (data['status'] ?? 'paid').toString().toLowerCase();

                  if (status == 'pending') {
                    pendingEarn += earned;
                  } else {
                    totalEarn += earned;
                    if (data['completedAt'] != null && data['completedAt'] is Timestamp) {
                      final date = (data['completedAt'] as Timestamp).toDate();
                      if (date.isAfter(todayStart)) {
                        todayEarn += earned;
                      }
                    }
                  }

                  DateTime itemDate = DateTime.now();
                  if (data['completedAt'] != null && data['completedAt'] is Timestamp) {
                    itemDate = (data['completedAt'] as Timestamp).toDate();
                  }

                  allItems.add(_HistoryItem(isTask: true, date: itemDate, data: data));
                }

                // Process withdrawals
                for (var doc in withdrawalDocs) {
                  final data = doc.data() as Map<String, dynamic>;
                  DateTime itemDate = DateTime.now();
                  if (data['requestedAt'] != null && data['requestedAt'] is Timestamp) {
                    itemDate = (data['requestedAt'] as Timestamp).toDate();
                  }
                  allItems.add(_HistoryItem(isTask: false, date: itemDate, data: data));
                }

                // Filter items by selected tab
                List<_HistoryItem> filteredItems;
                if (_selectedTab == 1) {
                  filteredItems = allItems.where((item) => item.isTask).toList();
                } else if (_selectedTab == 2) {
                  filteredItems = allItems.where((item) => !item.isTask).toList();
                } else {
                  filteredItems = List.from(allItems);
                }

                // Sort descending (newest first)
                filteredItems.sort((a, b) => b.date.compareTo(a.date));

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      // Balance Header Card
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: AppTheme.primaryGradient,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primary.withValues(alpha: 0.3),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'CURRENT BALANCE',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.monetization_on,
                                  color: AppTheme.accent,
                                  size: 34,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_formatCoins(user.coin)} Cent',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                Column(
                                  children: [
                                    Text(
                                      '${_formatCoins(todayEarn)}¢',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Today Earned',
                                      style: TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                  ],
                                ),
                                Container(width: 1, height: 28, color: Colors.white24),
                                Column(
                                  children: [
                                    Text(
                                      '${_formatCoins(totalEarn)}¢',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Total Earned',
                                      style: TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (pendingEarn > 0) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.hourglass_top,
                                      color: AppTheme.accent,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Pending: +${_formatCoins(pendingEarn)} Cent (৫-৭ দিন পর ব্যালেন্সে যোগ হবে)',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Monetag Sponsored Bonus Banner
                      InkWell(
                        onTap: () =>
                            MonetagService.openDirectLink(context: context),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0F766E), Color(0xFF134E4A)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF2DD4BF).withOpacity(0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color:
                                      const Color(0xFF2DD4BF).withOpacity(0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.bolt_rounded,
                                  color: Color(0xFF2DD4BF),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'ডেইলি বোনাস অফার (Daily Bonus)',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'বিজ্ঞাপন দেখে অতিরিক্ত কয়েন জিতে নিন',
                                      style: TextStyle(
                                        color: Color(0xFFCCFBF1),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2DD4BF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'ক্লেইম',
                                  style: TextStyle(
                                    color: Colors.black,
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
                      // Header Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _selectedTab == 1
                                  ? 'Task Rewards'
                                  : _selectedTab == 2
                                      ? 'Withdrawal History'
                                      : 'Activity & History',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                  ),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: () => Navigator.pushNamed(context, '/withdraw'),
                            icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                            label: const Text('Withdraw'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Tab Filter Selector
                      Row(
                        children: [
                          _buildTabButton(0, 'All History', allItems.length),
                          const SizedBox(width: 8),
                          _buildTabButton(
                            1,
                            'Task Rewards',
                            allItems.where((i) => i.isTask).length,
                          ),
                          const SizedBox(width: 8),
                          _buildTabButton(
                            2,
                            'Withdrawals',
                            allItems.where((i) => !i.isTask).length,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // History List View
                      Expanded(
                        child: filteredItems.isEmpty
                            ? _buildEmptyState()
                            : ListView.builder(
                                itemCount: filteredItems.length,
                                itemBuilder: (context, index) {
                                  final item = filteredItems[index];
                                  if (item.isTask) {
                                    return _buildTaskItem(item.data);
                                  } else {
                                    return _buildWithdrawalItem(item.data);
                                  }
                                },
                              ),
                      ),
                      const AdMobBanner(),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildTabButton(int index, String title, int count) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primary : AppTheme.cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.border,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            count > 0 ? '$title ($count)' : title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.white : AppTheme.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    String msg;
    if (_selectedTab == 1) {
      msg = 'No task rewards yet. Complete tasks from Work tab!';
    } else if (_selectedTab == 2) {
      msg = 'No withdrawals requested yet';
    } else {
      msg = 'No activity or transactions yet';
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_toggle_off,
            size: 48,
            color: AppTheme.textSecondary.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskItem(Map<String, dynamic> data) {
    final earned = (data['earnedCoin'] is num)
        ? (data['earnedCoin'] as num).toDouble()
        : (double.tryParse(data['earnedCoin']?.toString() ?? '0.3') ?? 0.3);
    final earnedStr = earned == earned.truncateToDouble()
        ? earned.toStringAsFixed(1)
        : earned.toStringAsFixed(2);

    final status = (data['status'] ?? 'paid').toString().toLowerCase();
    final isPending = status == 'pending';

    final campaignType = (data['campaignType'] ?? '').toString();
    final campaignTitle = (data['campaignTitle'] ?? 'Work').toString();

    // Determine Work Name (e.g. "Apps Work Reward: +0.3 Cent")
    String displayWorkName;
    IconData iconData;
    Color iconColor;

    if (campaignType.toLowerCase().contains('app') ||
        campaignTitle.toLowerCase().contains('app')) {
      displayWorkName = 'Apps Work';
      iconData = Icons.apps_rounded;
      iconColor = const Color(0xFF16A34A);
    } else if (campaignType.toLowerCase().contains('youtube')) {
      displayWorkName = 'YouTube Work';
      iconData = Icons.play_circle_fill_rounded;
      iconColor = Colors.redAccent;
    } else if (campaignType.toLowerCase().contains('facebook')) {
      displayWorkName = 'Facebook Work';
      iconData = Icons.thumb_up_rounded;
      iconColor = const Color(0xFF1877F2);
    } else if (campaignType.toLowerCase().contains('tiktok')) {
      displayWorkName = 'TikTok Work';
      iconData = Icons.music_note_rounded;
      iconColor = Colors.pinkAccent;
    } else if (campaignType.toLowerCase().contains('telegram')) {
      displayWorkName = 'Telegram Work';
      iconData = Icons.send_rounded;
      iconColor = const Color(0xFF0088CC);
    } else if (campaignType.toLowerCase().contains('website')) {
      displayWorkName = 'Website Work';
      iconData = Icons.language_rounded;
      iconColor = Colors.teal;
    } else if (campaignType.isNotEmpty) {
      displayWorkName = campaignType.endsWith('Work') ? campaignType : '$campaignType Work';
      iconData = Icons.task_alt_rounded;
      iconColor = AppTheme.primary;
    } else {
      displayWorkName = 'Apps Work';
      iconData = Icons.apps_rounded;
      iconColor = const Color(0xFF16A34A);
    }

    final rewardTitle = '$displayWorkName Reward: +$earnedStr Cent';

    DateTime? completedAt;
    if (data['completedAt'] != null && data['completedAt'] is Timestamp) {
      completedAt = (data['completedAt'] as Timestamp).toDate();
    }

    DateTime? payoutAt;
    if (data['payoutAt'] != null && data['payoutAt'] is Timestamp) {
      payoutAt = (data['payoutAt'] as Timestamp).toDate();
    }

    int daysLeft = 1;
    int hoursLeft = 24;
    if (payoutAt != null) {
      final diff = payoutAt.difference(DateTime.now());
      if (diff.isNegative) {
        hoursLeft = 0;
        daysLeft = 0;
      } else {
        hoursLeft = diff.inHours;
        daysLeft = diff.inDays + 1;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPending ? AppTheme.accent.withValues(alpha: 0.35) : AppTheme.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: iconColor.withValues(alpha: 0.15),
            child: Icon(iconData, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rewardTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        campaignTitle,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (completedAt != null) ...[
                      const Text(
                        ' • ',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                      Text(
                        DateFormat('dd MMM').format(completedAt),
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                if (isPending)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.hourglass_top, size: 12, color: AppTheme.accent),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            hoursLeft <= 24
                                ? (hoursLeft > 0
                                    ? 'Pending · $hoursLeft ঘন্টা বাকি (২৪ ঘন্টার মধ্যে যোগ হবে)'
                                    : 'Pending · শীঘ্রই অ্যাপ্রুভ হবে')
                                : 'Pending · $daysLeft দিন বাকি',
                            style: const TextStyle(
                              color: AppTheme.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.secondary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          size: 12,
                          color: AppTheme.secondary,
                        ),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Paid · ব্যালেন্সে যোগ হয়েছে',
                            style: TextStyle(
                              color: AppTheme.secondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '+$earnedStr¢',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: isPending ? AppTheme.accent : AppTheme.secondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawalItem(Map<String, dynamic> data) {
    final status = (data['status'] ?? 'pending').toString().toLowerCase();
    final method = data['method'] ?? 'Unknown';
    final amount = data['amount'] ?? 0;
    final createdAt = data['requestedAt'] != null
        ? (data['requestedAt'] as Timestamp).toDate()
        : DateTime.now();

    final isApproved = status == 'approved' || status == 'paid';
    final isPending = status == 'pending';
    final statusColor = isApproved
        ? AppTheme.secondary
        : isPending
            ? AppTheme.accent
            : Colors.redAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: statusColor.withValues(alpha: 0.12),
            child: Icon(
              isApproved
                  ? Icons.check
                  : isPending
                      ? Icons.hourglass_empty
                      : Icons.close,
              color: statusColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Withdrawal: $method',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('dd MMM yyyy, hh:mm a').format(createdAt),
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '-$amount Cent',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                status.toUpperCase(),
                style: TextStyle(
                  color: statusColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
