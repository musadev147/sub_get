import 'package:flutter/material.dart';
import 'package:sub_get/screens/app_detail_screen.dart';

class AppsScreen extends StatelessWidget {
  const AppsScreen({super.key});

  static const _apps = <(String, String, String, IconData)>[
    (
      'Facebook',
      'https://play.google.com/store/apps/details?id=com.facebook.katana',
      'Google Play',
      Icons.facebook,
    ),
    (
      'Instagram',
      'https://play.google.com/store/apps/details?id=com.instagram.android',
      'Google Play',
      Icons.camera_alt_outlined,
    ),
    (
      'TikTok',
      'https://www.tiktok.com/download',
      'TikTok website',
      Icons.music_note,
    ),
    (
      'Telegram',
      'https://play.google.com/store/apps/details?id=org.telegram.messenger',
      'Google Play',
      Icons.telegram,
    ),
    (
      'YouTube',
      'https://play.google.com/store/apps/details?id=com.google.android.youtube',
      'Google Play',
      Icons.smart_display_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Apps')),
    body: ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _apps.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final app = _apps[index];
        return Card(
          child: ListTile(
            leading: CircleAvatar(child: Icon(app.$4)),
            title: Text(app.$1),
            subtitle: Text('Download from ${app.$3}'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AppDetailScreen(
                  name: app.$1,
                  downloadUrl: app.$2,
                  storeName: app.$3,
                  criteria: _criteriaFor(app.$1),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  static List<String> _criteriaFor(String appName) => switch (appName) {
    'Facebook' => const [
      'Install Facebook from the official store.',
      'Open the app and sign in to your account.',
    ],
    'Instagram' => const [
      'Install Instagram from the official store.',
      'Open the app and sign in to your account.',
    ],
    'TikTok' => const [
      'Install TikTok from the official source.',
      'Open the app and sign in to your account.',
    ],
    'Telegram' => const [
      'Install Telegram from the official store.',
      'Open the app and finish setting up your account.',
    ],
    'YouTube' => const [
      'Install YouTube from the official store.',
      'Open the app and sign in to your Google account.',
    ],
    _ => const [
      'Install the app from its official source.',
      'Open the app and complete its setup.',
    ],
  };
}
