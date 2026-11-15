import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sub_get/theme.dart';

class AppUpdateInfo {
  final int latestBuildNumber;
  final String latestVersionName;
  final String releaseNotes;
  final bool forceUpdate;
  final String playStoreUrl;

  AppUpdateInfo({
    required this.latestBuildNumber,
    required this.latestVersionName,
    required this.releaseNotes,
    required this.forceUpdate,
    required this.playStoreUrl,
  });

  factory AppUpdateInfo.fromFirestore(Map<String, dynamic>? data) {
    if (data == null) {
      return AppUpdateInfo(
        latestBuildNumber: 5,
        latestVersionName: '1.0.3',
        releaseNotes: 'Performance improvements and bug fixes.',
        forceUpdate: false,
        playStoreUrl: 'https://play.google.com/store/apps/details?id=musadev.social.booster',
      );
    }
    return AppUpdateInfo(
      latestBuildNumber: (data['latestBuildNumber'] as num?)?.toInt() ?? 5,
      latestVersionName: data['latestVersionName']?.toString() ?? '1.0.3',
      releaseNotes: data['releaseNotes']?.toString() ?? 'Exciting new features, 0.3¢ task rewards, and stability improvements.',
      forceUpdate: data['forceUpdate'] == true,
      playStoreUrl: data['playStoreUrl']?.toString() ?? 'https://play.google.com/store/apps/details?id=musadev.social.booster',
    );
  }
}

class AppUpdateService {
  static final AppUpdateService _instance = AppUpdateService._internal();
  factory AppUpdateService() => _instance;
  AppUpdateService._internal();

  static const String currentVersionName = '1.0.3';
  static const int currentBuildNumber = 5;
  static const String playStorePackage = 'musadev.social.booster';

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  bool _dialogShownThisSession = false;

  Future<AppUpdateInfo> fetchUpdateInfo() async {
    try {
      final doc = await _db.collection('app_config').doc('update').get();
      if (!doc.exists) {
        // Initialize default remote update config in Firestore
        final initialInfo = AppUpdateInfo(
          latestBuildNumber: currentBuildNumber,
          latestVersionName: currentVersionName,
          releaseNotes: 'Fixed 0.3¢ reward accumulation, Gmail verification, and security upgrades.',
          forceUpdate: false,
          playStoreUrl: 'https://play.google.com/store/apps/details?id=$playStorePackage',
        );
        await _db.collection('app_config').doc('update').set({
          'latestBuildNumber': initialInfo.latestBuildNumber,
          'latestVersionName': initialInfo.latestVersionName,
          'releaseNotes': initialInfo.releaseNotes,
          'forceUpdate': initialInfo.forceUpdate,
          'playStoreUrl': initialInfo.playStoreUrl,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return initialInfo;
      }
      return AppUpdateInfo.fromFirestore(doc.data());
    } catch (e) {
      debugPrint('Failed to fetch update info: $e');
      return AppUpdateInfo(
        latestBuildNumber: currentBuildNumber,
        latestVersionName: currentVersionName,
        releaseNotes: 'Bug fixes and performance upgrades.',
        forceUpdate: false,
        playStoreUrl: 'https://play.google.com/store/apps/details?id=$playStorePackage',
      );
    }
  }

  Future<void> checkForUpdate(
    BuildContext context, {
    bool showNoUpdateDialog = false,
  }) async {
    if (!showNoUpdateDialog && _dialogShownThisSession) {
      return;
    }

    final info = await fetchUpdateInfo();

    if (!context.mounted) return;

    if (info.latestBuildNumber > currentBuildNumber) {
      _dialogShownThisSession = true;
      _showUpdateDialog(context, info);
    } else if (showNoUpdateDialog) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.white),
              const SizedBox(width: 8),
              Text('You are using the latest version (v$currentVersionName).'),
            ],
          ),
          backgroundColor: AppTheme.secondary,
        ),
      );
    }
  }

  void _showUpdateDialog(BuildContext context, AppUpdateInfo info) {
    showDialog(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (ctx) {
        return PopScope(
          canPop: !info.forceUpdate,
          child: AlertDialog(
            backgroundColor: AppTheme.cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: AppTheme.primary, width: 1.5),
            ),
            title: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: AppTheme.primaryLight,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Update Available! 🎉',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Version ${info.latestVersionName} (Current: v$currentVersionName)',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'What\'s New:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Text(
                    info.releaseNotes,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ),
                if (info.forceUpdate) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '⚠️ This update is required to continue using the app.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              if (!info.forceUpdate)
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Later',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  await launchPlayStore(info.playStoreUrl);
                },
                child: const Text(
                  'Update Now',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> launchPlayStore([String? customUrl]) async {
    final marketUri = Uri.parse('market://details?id=$playStorePackage');
    final webUri = Uri.parse(customUrl ?? 'https://play.google.com/store/apps/details?id=$playStorePackage');

    try {
      if (await canLaunchUrl(marketUri)) {
        await launchUrl(marketUri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('Could not launch Play Store: $e');
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  // Admin method to push update to all active users
  Future<void> adminPublishUpdate({
    required int latestBuildNumber,
    required String latestVersionName,
    required String releaseNotes,
    required bool forceUpdate,
  }) async {
    await _db.collection('app_config').doc('update').set({
      'latestBuildNumber': latestBuildNumber,
      'latestVersionName': latestVersionName,
      'releaseNotes': releaseNotes,
      'forceUpdate': forceUpdate,
      'playStoreUrl': 'https://play.google.com/store/apps/details?id=$playStorePackage',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
