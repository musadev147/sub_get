import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class TelegramScreen extends StatelessWidget {
  const TelegramScreen({super.key});

  static final Uri _group = Uri.parse('https://t.me/onlineuddekta');

  Future<void> _openGroup(BuildContext context) async {
    final opened = await launchUrl(
      _group,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open Telegram.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Telegram')),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.telegram, size: 68, color: Color(0xFF0088CC)),
          const SizedBox(height: 18),
          Text(
            'Join our Telegram group',
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          const Text(
            'Open the group and choose Join in Telegram. You can read and react to posts there, then return to Social Booster whenever you are ready.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _openGroup(context),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open Telegram group'),
          ),
        ],
      ),
    ),
  );
}
