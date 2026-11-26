import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class MonetagService {
  static const String defaultDirectLink = 'https://uplcm.com/4/12343418';
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static String _cachedLink = defaultDirectLink;
  static bool _cachedEnabled = true;
  static bool _hasLoaded = false;

  /// Loads Monetag configuration from Firestore app_settings/monetag
  static Future<void> init() async {
    try {
      final doc = await _firestore.collection('app_settings').doc('monetag').get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        _cachedLink = data['directLink']?.toString().trim().isNotEmpty == true
            ? data['directLink'].toString().trim()
            : defaultDirectLink;
        _cachedEnabled = data['enabled'] ?? true;
        _hasLoaded = true;
      }
    } catch (e) {
      debugPrint('Error loading Monetag settings: $e');
    }
  }

  /// Returns current direct link
  static Future<String> getDirectLink() async {
    if (!_hasLoaded) {
      await init();
    }
    return _cachedLink;
  }

  /// Checks if Monetag ads are globally enabled
  static Future<bool> isEnabled() async {
    if (!_hasLoaded) {
      await init();
    }
    return _cachedEnabled;
  }

  /// Opens the Monetag Direct Link in external browser
  static Future<bool> openDirectLink({BuildContext? context}) async {
    try {
      final link = await getDirectLink();
      final uri = Uri.parse(link);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        return await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      return opened;
    } catch (e) {
      debugPrint('Failed to open Monetag link: $e');
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open ad link: $e')),
        );
      }
      return false;
    }
  }

  /// Save settings from Admin Portal
  static Future<void> saveSettings({
    required String directLink,
    required bool enabled,
  }) async {
    final cleanLink = directLink.trim().isNotEmpty ? directLink.trim() : defaultDirectLink;
    await _firestore.collection('app_settings').doc('monetag').set({
      'directLink': cleanLink,
      'enabled': enabled,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _cachedLink = cleanLink;
    _cachedEnabled = enabled;
    _hasLoaded = true;
  }
}
