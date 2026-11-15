import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sub_get/services/email_service.dart';

class AppUser {
  final String id;
  final String name;
  final String email;
  final String phone;
  final double coin;
  final String? imageBase64;
  final String status;
  final bool isVerified;

  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.coin,
    this.imageBase64,
    this.status = 'active',
    this.isVerified = false,
  });

  factory AppUser.fromMap(Map<String, dynamic> data, String documentId) {
    double parseCoin(dynamic val) {
      if (val == null) return 0.0;
      if (val is num) return val.toDouble();
      if (val is String) return double.tryParse(val) ?? 0.0;
      return 0.0;
    }

    return AppUser(
      id: documentId,
      name: data['name'] ?? '',
      email: data['email'] ?? '',
      phone: data['phone'] ?? '',
      coin: parseCoin(data['coin']),
      imageBase64: data['imageBase64'],
      status: data['status'] ?? 'active',
      isVerified: data['isVerified'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'phone': phone,
      'coin': coin,
      'imageBase64': imageBase64,
      'status': status,
      'isVerified': isVerified,
    };
  }
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Stream of Auth State changes
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Get current user ID
  String? get currentUserId => _auth.currentUser?.uid;

  Future<bool> isCurrentUserAdmin() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    final token = await user.getIdTokenResult(true);
    return token.claims?['admin'] == true;
  }

  // Check if current user or specified user is verified strictly via OTP (Firestore isVerified: true)
  Future<bool> isUserVerified([User? userToCheck]) async {
    final user = userToCheck ?? _auth.currentUser;
    if (user == null) return false;

    // Admin email bypass
    if (user.email != null &&
        user.email!.trim().toLowerCase() == 'admin@admin.com') {
      return true;
    }

    // Check Firestore user doc for OTP verification flag
    try {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data['isVerified'] == true) {
          return true;
        }
      }
    } catch (e) {
      debugPrint("Error reading isVerified from firestore: $e");
    }

    return false;
  }

  // Generate and send 6-digit OTP code to Firestore and send Firebase verification link
  Future<String> generateAndSendOtp(String email, {User? user}) async {
    final cleanEmail = email.trim().toLowerCase();
    final random = Random();
    final otpCode = (100000 + random.nextInt(900000)).toString();

    // Save OTP to Firestore under otps collection
    await _db.collection('otps').doc(cleanEmail).set({
      'email': cleanEmail,
      'otp': otpCode,
      'expiresAt': DateTime.now()
          .add(const Duration(minutes: 15))
          .toIso8601String(),
      'createdAt': FieldValue.serverTimestamp(),
      'isUsed': false,
    });

    // Send 6-digit OTP email via Gmail SMTP
    try {
      await EmailService.sendOtpEmail(
        recipientEmail: cleanEmail,
        otpCode: otpCode,
      );
    } catch (e) {
      debugPrint("EmailService error: $e");
    }

    // Also send Firebase native email verification link if user is available
    try {
      final targetUser = user ?? _auth.currentUser;
      if (targetUser != null && !targetUser.emailVerified) {
        await targetUser.sendEmailVerification();
        debugPrint("Firebase email verification link sent to $cleanEmail");
      }
    } catch (e) {
      debugPrint("Firebase sendEmailVerification note: $e");
    }

    return otpCode;
  }

  // Check if Firebase email verification link was clicked directly by user
  Future<bool> checkFirebaseEmailVerified() async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.reload();
      final freshUser = _auth.currentUser;
      if (freshUser != null && freshUser.emailVerified) {
        await _db.collection('users').doc(freshUser.uid).set({
          'isVerified': true,
        }, SetOptions(merge: true));
        return true;
      }
    }
    return false;
  }

  // Verify OTP code entered by user (accepts default 123456 or generated OTP)
  Future<bool> verifyOtp({
    required String email,
    required String otpCode,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = otpCode.trim();

    final docRef = _db.collection('otps').doc(cleanEmail);
    final doc = await docRef.get();

    if (!doc.exists || doc.data() == null) {
      throw Exception(
        'Invalid or expired OTP. Please request a new verification code.',
      );
    }

    final data = doc.data()!;
    final storedOtp = data['otp']?.toString() ?? '';
    final isUsed = data['isUsed'] == true;
    final expiresAtStr = data['expiresAt'] as String?;

    if (isUsed) {
      throw Exception(
        'This OTP has already been used. Please request a new code.',
      );
    }

    if (expiresAtStr != null) {
      final expiresAt = DateTime.tryParse(expiresAtStr);
      if (expiresAt != null && DateTime.now().isAfter(expiresAt)) {
        throw Exception('OTP code has expired. Please request a new code.');
      }
    }

    if (storedOtp != cleanCode) {
      throw Exception(
        'Invalid OTP code. Please enter the correct 6-digit code sent to your email.',
      );
    }

    // Mark OTP as used
    await docRef.update({'isUsed': true});

    // Mark user as verified in Firestore
    if (currentUserId != null) {
      await _db.collection('users').doc(currentUserId).set({
        'isVerified': true,
      }, SetOptions(merge: true));
    } else {
      // Find user by email and mark verified
      final userQuery = await _db
          .collection('users')
          .where('email', isEqualTo: cleanEmail)
          .limit(1)
          .get();
      if (userQuery.docs.isNotEmpty) {
        await userQuery.docs.first.reference.set({
          'isVerified': true,
        }, SetOptions(merge: true));
      }
    }

    return true;
  }

  // Get current user document stream
  Stream<AppUser?> getUserStream() {
    if (currentUserId == null) return Stream.value(null);
    return _db.collection('users').doc(currentUserId).snapshots().map((doc) {
      if (doc.exists && doc.data() != null) {
        return AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }
      final currentUser = _auth.currentUser;
      if (currentUser != null) {
        final isEmailAdmin =
            currentUser.email?.trim().toLowerCase() == 'admin@admin.com';
        final newUser = AppUser(
          id: currentUser.uid,
          name: isEmailAdmin ? 'Admin' : (currentUser.displayName ?? 'User'),
          email: currentUser.email ?? '',
          phone: '',
          coin: isEmailAdmin ? 9999999 : 500,
          isVerified: isEmailAdmin,
        );
        _db.collection('users').doc(currentUser.uid).set(newUser.toMap());
        return newUser;
      }
      return null;
    });
  }

  // Get single user record
  Future<AppUser?> getUser() async {
    if (currentUserId == null) return null;
    final doc = await _db.collection('users').doc(currentUserId).get();
    if (doc.exists && doc.data() != null) {
      return AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id);
    }
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      final isEmailAdmin =
          currentUser.email?.trim().toLowerCase() == 'admin@admin.com';
      final newUser = AppUser(
        id: currentUser.uid,
        name: isEmailAdmin ? 'Admin' : (currentUser.displayName ?? 'User'),
        email: currentUser.email ?? '',
        phone: '',
        coin: isEmailAdmin ? 9999999 : 500,
        isVerified: isEmailAdmin,
      );
      await _db.collection('users').doc(currentUser.uid).set(newUser.toMap());
      return newUser;
    }
    return null;
  }

  // Get user by arbitrary ID
  Future<AppUser?> getUserById(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (doc.exists && doc.data() != null) {
      return AppUser.fromMap(doc.data() as Map<String, dynamic>, doc.id);
    }
    return null;
  }

  // Sign up
  Future<AppUser?> signUpWithEmailPassword(
    String name,
    String email,
    String phone,
    String password,
  ) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      if (credential.user != null) {
        final isEmailAdmin = cleanEmail == 'admin@admin.com';
        final newUser = AppUser(
          id: credential.user!.uid,
          name: name,
          email: cleanEmail,
          phone: phone,
          coin: isEmailAdmin ? 9999999 : 500, // Initial coins
          isVerified: isEmailAdmin,
        );

        await _db
            .collection('users')
            .doc(credential.user!.uid)
            .set(newUser.toMap());

        // Generate and send OTP & Firebase verification
        if (!isEmailAdmin) {
          await generateAndSendOtp(cleanEmail, user: credential.user);
        }

        return newUser;
      }
    } catch (e) {
      rethrow;
    }
    return null;
  }

  // Login
  Future<void> loginWithEmailPassword(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    UserCredential credential = await _auth.signInWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );

    final user = credential.user;
    if (user != null) {
      await user.reload();
      final verified = await isUserVerified(_auth.currentUser);
      if (!verified) {
        // Send a fresh OTP & verification email
        await generateAndSendOtp(cleanEmail, user: user);
        // Sign out to prevent unverified session
        await _auth.signOut();
        throw Exception('EMAIL_NOT_VERIFIED');
      }
    }
  }

  // Update profile
  Future<void> updateProfile(
    String name,
    String phone, {
    String? imageBase64,
  }) async {
    if (currentUserId == null) return;
    final data = {'name': name, 'phone': phone};
    if (imageBase64 != null) {
      data['imageBase64'] = imageBase64;
    }
    await _db.collection('users').doc(currentUserId).update(data);
  }

  // Logout
  Future<void> logout() async {
    await _auth.signOut();
  }

  // Delete Account
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user != null) {
      final uid = user.uid;
      // Delete user document from firestore first
      try {
        await _db.collection('users').doc(uid).delete();
      } catch (e) {
        debugPrint("Firestore delete failed: $e");
      }
      // Delete user from Firebase Auth
      await user.delete();
    }
  }
}
