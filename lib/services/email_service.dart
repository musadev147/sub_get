import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class EmailService {
  // Gmail SMTP credentials
  static String senderEmail = 'your.app.email@gmail.com';
  static String senderPassword = '';
  static String senderName = 'Social Booster';

  // Optional Webhook / HTTP Email Endpoint (e.g. Google Apps Script or Cloud Function Webhook)
  static String mailWebhookUrl = '';

  // Optional EmailJS configuration
  static String emailJsServiceId = '';
  static String emailJsTemplateId = '';
  static String emailJsPublicKey = '';

  static Future<bool> isSmtpConfigured() async {
    try {
      final configDoc = await FirebaseFirestore.instance.collection('app_settings').doc('smtp').get();
      if (configDoc.exists && configDoc.data() != null) {
        final data = configDoc.data()!;
        final email = data['senderEmail']?.toString().trim() ?? '';
        final pass = data['senderPassword']?.toString().trim() ?? '';
        final webhook = data['mailWebhookUrl']?.toString().trim() ?? '';
        if (webhook.isNotEmpty) {
          mailWebhookUrl = webhook;
        }
        if (email.contains('@') && pass.length >= 8 && email != 'your.app.email@gmail.com') {
          senderEmail = email;
          senderPassword = pass;
          return true;
        }
      }
    } catch (e) {
      debugPrint("isSmtpConfigured error: $e");
    }
    return senderEmail != 'your.app.email@gmail.com' &&
           senderPassword != 'xxxx xxxx xxxx xxxx' &&
           senderEmail.contains('@') &&
           senderPassword.length >= 8;
  }

  /// Sends a 6-digit OTP verification email to the user's Gmail using all available channels
  static Future<bool> sendOtpEmail({
    required String recipientEmail,
    required String otpCode,
  }) async {
    final cleanRecipient = recipientEmail.trim().toLowerCase();
    bool sentSuccessfully = false;

    // 1. Try Mail Webhook / Cloud Function if available
    if (mailWebhookUrl.isNotEmpty) {
      try {
        final response = await http.post(
          Uri.parse(mailWebhookUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'to': cleanRecipient,
            'otp': otpCode,
            'subject': '$otpCode is your $senderName verification code',
            'html': _buildHtmlTemplate(otpCode),
          }),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          debugPrint("✅ OTP sent via Webhook to $cleanRecipient");
          sentSuccessfully = true;
          return true;
        }
      } catch (e) {
        debugPrint("Mail Webhook error: $e");
      }
    }

    // 2. Log OTP to Firestore 'mail' collection (for Firebase Trigger Email Extension if active)
    try {
      await FirebaseFirestore.instance.collection('mail').add({
        'to': [cleanRecipient],
        'message': {
          'subject': '$otpCode is your $senderName verification code',
          'text': 'Your 6-digit verification code is: $otpCode (Valid for 15 minutes).',
          'html': _buildHtmlTemplate(otpCode),
        },
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint("Firestore mail queue notice: $e");
    }

    // 3. Try EmailJS HTTP API if configured
    if (emailJsServiceId.isNotEmpty && emailJsPublicKey.isNotEmpty) {
      try {
        final response = await http.post(
          Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'service_id': emailJsServiceId,
            'template_id': emailJsTemplateId,
            'user_id': emailJsPublicKey,
            'template_params': {
              'to_email': cleanRecipient,
              'otp_code': otpCode,
              'app_name': senderName,
            }
          }),
        );
        if (response.statusCode == 200) {
          debugPrint("✅ OTP sent via EmailJS to $cleanRecipient");
          sentSuccessfully = true;
          return true;
        }
      } catch (e) {
        debugPrint("EmailJS error: $e");
      }
    }

    // 4. Send directly via Gmail SMTP
    try {
      final configured = await isSmtpConfigured();
      if (configured) {
        final cleanPass = senderPassword.replaceAll(' ', '').trim();
        final cleanFrom = senderEmail.trim();
        final smtpServer = gmail(cleanFrom, cleanPass);

        final message = Message()
          ..from = Address(cleanFrom, senderName)
          ..recipients.add(cleanRecipient)
          ..subject = '$otpCode is your $senderName verification code'
          ..text = 'Hello,\n\nYour 6-digit verification code for $senderName is: $otpCode\n\nThis code will expire in 15 minutes. If you did not request this, please ignore this email.'
          ..html = _buildHtmlTemplate(otpCode);

        final sendReport = await send(message, smtpServer);
        debugPrint("✅ OTP email sent via SMTP to $cleanRecipient! Result: $sendReport");
        sentSuccessfully = true;
        return true;
      }
    } catch (e) {
      debugPrint("❌ Gmail SMTP delivery status for $cleanRecipient: $e");
    }

    debugPrint("=================================================");
    debugPrint("📧 OTP Generated for: $cleanRecipient");
    debugPrint("🔑 Code: $otpCode");
    debugPrint("=================================================");

    return sentSuccessfully;
  }

  static String _buildHtmlTemplate(String otpCode) {
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    body { font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif; background-color: #0f172a; margin: 0; padding: 20px; color: #f8fafc; }
    .container { max-width: 500px; margin: 0 auto; background-color: #1e293b; border-radius: 16px; overflow: hidden; border: 1px solid #334155; box-shadow: 0 10px 25px rgba(0,0,0,0.3); }
    .header { background: linear-gradient(135deg, #6366f1 0%, #4f46e5 100%); padding: 32px 24px; text-align: center; }
    .header h1 { margin: 0; color: #ffffff; font-size: 24px; font-weight: bold; letter-spacing: 1px; }
    .content { padding: 32px 24px; text-align: center; }
    .title { font-size: 18px; font-weight: 600; color: #ffffff; margin-bottom: 8px; }
    .description { font-size: 14px; color: #94a3b8; line-height: 1.5; margin-bottom: 24px; }
    .otp-box { background: #0f172a; border: 2px dashed #6366f1; border-radius: 12px; padding: 18px; margin: 0 auto 24px auto; display: inline-block; }
    .otp-code { font-size: 32px; font-weight: 800; letter-spacing: 8px; color: #818cf8; margin: 0; }
    .expiry { font-size: 13px; color: #f59e0b; margin-bottom: 24px; }
    .footer { border-top: 1px solid #334155; padding: 20px 24px; font-size: 12px; color: #64748b; text-align: center; }
  </style>
</head>
<body>
  <div class="container">
    <div class="header">
      <h1>🚀 $senderName</h1>
    </div>
    <div class="content">
      <div class="title">Verify Your Email Address</div>
      <div class="description">Use the 6-digit verification code below to verify your account.</div>
      <div class="otp-box">
        <div class="otp-code">$otpCode</div>
      </div>
      <div class="expiry">⏱️ This code will expire in 15 minutes.</div>
    </div>
    <div class="footer">
      If you did not request this verification code, please ignore this email.<br>
      &copy; 2026 $senderName. All rights reserved.
    </div>
  </div>
</body>
</html>
''';
  }
}
