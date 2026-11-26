import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class SupportChannels {
  final String telegram;
  final String whatsapp;
  final String email;

  const SupportChannels({
    this.telegram = '@onlineuddekta',
    this.whatsapp = '+880 1700-000000',
    this.email = 'support@socialbooster.com',
  });

  factory SupportChannels.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const SupportChannels();
    return SupportChannels(
      telegram: data['telegram']?.toString().trim().isNotEmpty == true
          ? data['telegram'].toString().trim()
          : '@onlineuddekta',
      whatsapp: data['whatsapp']?.toString().trim().isNotEmpty == true
          ? data['whatsapp'].toString().trim()
          : '+880 1700-000000',
      email: data['email']?.toString().trim().isNotEmpty == true
          ? data['email'].toString().trim()
          : 'support@socialbooster.com',
    );
  }

  Map<String, dynamic> toMap() => {
        'telegram': telegram,
        'whatsapp': whatsapp,
        'email': email,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

class SupportChannelsService {
  static final _db = FirebaseFirestore.instance;

  static Stream<SupportChannels> streamChannels() {
    return _db
        .collection('app_settings')
        .doc('contact_channels')
        .snapshots()
        .map((doc) {
      if (doc.exists && doc.data() != null) {
        return SupportChannels.fromMap(doc.data()!);
      }
      return const SupportChannels();
    });
  }

  static Future<SupportChannels> getChannels() async {
    try {
      final doc =
          await _db.collection('app_settings').doc('contact_channels').get();
      if (doc.exists && doc.data() != null) {
        return SupportChannels.fromMap(doc.data()!);
      }
    } catch (e) {
      debugPrint('Error getting support channels: $e');
    }
    return const SupportChannels();
  }

  static Future<void> saveChannels({
    required String telegram,
    required String whatsapp,
    required String email,
  }) async {
    await _db.collection('app_settings').doc('contact_channels').set({
      'telegram': telegram.trim(),
      'whatsapp': whatsapp.trim(),
      'email': email.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<bool> launchTelegram(String telegramInput) async {
    final trimmed = telegramInput.trim();
    Uri? uri;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      uri = Uri.tryParse(trimmed);
    } else {
      final username = trimmed.replaceAll('@', '').trim();
      uri = Uri.tryParse('https://t.me/$username');
    }
    if (uri != null) {
      try {
        final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (opened) return true;
      } catch (_) {}
      try {
        return await launchUrl(uri);
      } catch (_) {}
    }
    return false;
  }

  static Future<bool> launchWhatsApp(String whatsappInput) async {
    final cleanNumber = whatsappInput.replaceAll(RegExp(r'[^0-9+]'), '');
    final numberWithoutPlus = cleanNumber.replaceAll('+', '');
    final uri = Uri.tryParse('https://wa.me/$numberWithoutPlus');
    if (uri != null) {
      try {
        final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (opened) return true;
      } catch (_) {}
      try {
        return await launchUrl(uri);
      } catch (_) {}
    }
    return false;
  }

  static Future<bool> launchEmail(String emailInput) async {
    final trimmed = emailInput.trim();
    final uri = Uri(
      scheme: 'mailto',
      path: trimmed,
      queryParameters: {'subject': 'Support Request - Social Booster'},
    );
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}
