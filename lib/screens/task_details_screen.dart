import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sub_get/mock_database.dart';
import 'package:sub_get/theme.dart';

import 'package:sub_get/services/firestore_service.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/services/monetag_service.dart';
import 'package:sub_get/widgets/admob_banner.dart';
import 'package:sub_get/screens/webview_task_screen.dart';

class TaskDetailsScreen extends StatefulWidget {
  const TaskDetailsScreen({super.key});

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen>
    with WidgetsBindingObserver {
  late Campaign campaign;
  TaskAttempt? activeAttempt;

  String? _getYouTubeId(String url) {
    try {
      final uri = Uri.parse(url);
      if (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) {
        if (uri.host.contains('youtu.be')) {
          return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
        }
        if (uri.queryParameters.containsKey('v')) {
          return uri.queryParameters['v'];
        }
        if (uri.pathSegments.contains('embed')) {
          final index = uri.pathSegments.indexOf('embed');
          if (index + 1 < uri.pathSegments.length) {
            return uri.pathSegments[index + 1];
          }
        }
        if (uri.pathSegments.contains('v')) {
          final index = uri.pathSegments.indexOf('v');
          if (index + 1 < uri.pathSegments.length) {
            return uri.pathSegments[index + 1];
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Widget _buildStatItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppTheme.textSecondary),
            const SizedBox(width: 6),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
        ),
      ],
    );
  }

  Widget _buildStatDivider() {
    return Container(height: 20, width: 1, color: AppTheme.border);
  }

  bool get isApps =>
      campaign.type.toLowerCase().contains('apps') ||
      campaign.type.toLowerCase().contains('app');

  Color _accentForTask() => isApps
      ? const Color(0xFF16A34A)
      : AppTheme.primary;

  Color _lightAccentForTask() => isApps
      ? const Color(0xFF4ADE80)
      : AppTheme.primaryLight;

  bool _isTaskStarted = false;
  bool _isValidationReady = false;
  bool _isVerifying = false;
  bool _taskFailed = false;
  bool _appLinkOpened = false;
  File? _proofImageFile;
  bool _isSubmittingProof = false;
  final _proofNotesController = TextEditingController();
  Map<String, dynamic>? _existingAttempt;
  bool _isLoadingAttempt = true;
  DateTime? _taskStartTime;
  int _secondsAccumulated = 0;
  Timer? _countdownTimer;
  int _timeLeft = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    campaign = ModalRoute.of(context)!.settings.arguments as Campaign;
    if (!_isTaskStarted) {
      _timeLeft = campaign.stayTime;
    }
    if (isApps) {
      _checkExistingAttempt();
    }
  }

  Future<void> _checkExistingAttempt() async {
    final userId = AuthService().currentUserId;
    if (userId == null) {
      if (mounted) setState(() => _isLoadingAttempt = false);
      return;
    }
    try {
      final attempt = await FirestoreService().getTaskAttemptForCampaign(
        userId,
        campaign.id,
      );
      if (!mounted) return;
      setState(() {
        _existingAttempt = attempt;
        _isLoadingAttempt = false;
        if (attempt != null) {
          _appLinkOpened = true;
        }
      });

      // Check if 24 hours have elapsed
      if (attempt != null && attempt['status'] == 'pending') {
        final payoutAt = attempt['payoutAt'];
        if (payoutAt is Timestamp && payoutAt.toDate().isBefore(DateTime.now())) {
          await FirestoreService().settleDueTaskRewards(userId);
          final updated = await FirestoreService().getTaskAttemptForCampaign(
            userId,
            campaign.id,
          );
          if (mounted && updated != null) {
            setState(() => _existingAttempt = updated);
          }
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAttempt = false);
    }
  }

  Future<void> _pickProofImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() {
          _proofImageFile = File(picked.path);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error selecting image: $e')),
        );
      }
    }
  }

  Future<void> _submitAppsProof() async {
    final user = AuthService().currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in first.')),
      );
      return;
    }
    if (!_appLinkOpened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please open the work link first!')),
      );
      return;
    }
    if (_proofImageFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a screenshot of your completed work!')),
      );
      return;
    }

    setState(() => _isSubmittingProof = true);
    try {
      final fileName = 'proof_${user.uid}_${campaign.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ref = FirebaseStorage.instance.ref().child('task_proofs').child(fileName);
      final uploadTask = await ref.putFile(
        _proofImageFile!,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await uploadTask.ref.getDownloadURL();

      final proofNotes = _proofNotesController.text.trim();
      await FirestoreService().submitTaskProof(
        campaign,
        user.uid,
        proofNotes.isNotEmpty ? proofNotes : 'Screenshot proof attached',
        screenshotUrl: downloadUrl,
        workerEmail: user.email,
        holdingHours: 24,
      );

      await _checkExistingAttempt();

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppTheme.cardBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.hourglass_top, color: AppTheme.accent),
                SizedBox(width: 8),
                Text('প্রুফ জমা হয়েছে!'),
              ],
            ),
            content: const Text(
              'আপনার কাজের স্ক্রিনশট প্রুফ জমা নেওয়া হয়েছে। এটি এখন Pending অবস্থায় আছে এবং ২৪ ঘন্টার মধ্যে রিভিউ হয়ে স্বয়ংক্রিয়ভাবে আপনার ব্যালেন্সে কয়েন যুক্ত হবে।',
              style: TextStyle(height: 1.4),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('ঠিক আছে'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit proof: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmittingProof = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _proofNotesController.dispose();
    super.dispose();
  }

  // Removed buggy AppLifecycleState tracking.
  // We will track time absolutely since task start.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No-op
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_taskStartTime != null) {
        final elapsed = DateTime.now().difference(_taskStartTime!).inSeconds;
        setState(() {
          _timeLeft = (campaign.stayTime - elapsed).clamp(0, campaign.stayTime);
          if (_timeLeft <= 0) {
            _isValidationReady = true;
            _countdownTimer?.cancel();
          }
        });
      }
    });
  }

  Future<void> _startTask() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WebviewTaskScreen(campaign: campaign),
      ),
    );

    if (result == true && mounted) {
      Navigator.pop(
        context,
      ); // Return to work tab if task was completed successfully
    }
  }

  Future<void> _openAppWorkLink() async {
    final uri = Uri.tryParse(campaign.link);
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the work link.')),
        );
      }
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened && mounted) {
        setState(() => _appLinkOpened = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('কাজের লিংক ওপেন হয়েছে। কাজটি সম্পন্ন করে স্ক্রিনশট নিন!'),
            backgroundColor: Color(0xFF16A34A),
            duration: Duration(seconds: 4),
          ),
        );
      }
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the work link.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the work link.')),
        );
      }
    }
  }

  Future<void> _openTelegramProof() async {
    final uri = Uri.parse('https://t.me/onlineuddekta');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Telegram: $e')),
        );
      }
    }
  }

  Widget _buildAppsWorkSection() {
    if (_isLoadingAttempt) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(color: Color(0xFF16A34A)),
        ),
      );
    }

    if (_existingAttempt != null) {
      final status =
          (_existingAttempt!['status'] ?? 'pending').toString().toLowerCase();
      if (status == 'paid' || status == 'approved') {
        return _buildApprovedProofCard(_existingAttempt!);
      } else if (status == 'rejected') {
        return _buildRejectedProofCard(_existingAttempt!);
      } else {
        return _buildPendingProofCard(_existingAttempt!);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          icon: Icon(
            _appLinkOpened ? Icons.check_circle_rounded : Icons.open_in_new,
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor:
                _appLinkOpened ? const Color(0xFF15803D) : const Color(0xFF16A34A),
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: _openAppWorkLink,
          label: Text(
            _appLinkOpened
                ? '১. কাজের লিংক ওপেন করা হয়েছে ✓'
                : '১. কাজের লিংক ওপেন করুন (Open Work Link)',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 16),
        if (!_appLinkOpened)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: AppTheme.textSecondary),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'প্রথমে উপরের "Open Work Link" বাটনে ক্লিক করে কাজ শুরু করুন। কাজটি সম্পন্ন করে একটি পরিষ্কার স্ক্রিনশট নিন, এরপর নিচে প্রুফ হিসেবে স্ক্রিনশট আপলোড করুন।',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF16A34A).withOpacity(0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Color(0xFF4ADE80),
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      '২. কাজের স্ক্রিনশট প্রুফ জমা দিন',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF4ADE80),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'কাজটি করার পর তার একটি স্ক্রিনশট নিন এবং নিচে যুক্ত করুন।',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 14),
                if (_proofImageFile != null) ...[
                  Stack(
                    alignment: Alignment.topRight,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          _proofImageFile!,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: CircleAvatar(
                          backgroundColor: Colors.black87,
                          radius: 16,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: Colors.white,
                            ),
                            onPressed: () =>
                                setState(() => _proofImageFile = null),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        onPressed: () => _pickProofImage(ImageSource.gallery),
                        label: Text(
                          _proofImageFile == null
                              ? 'গ্যালারি থেকে নিন'
                              : 'স্ক্রিনশট পরিবর্তন',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4ADE80),
                          side: const BorderSide(color: Color(0xFF16A34A)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      onPressed: () => _pickProofImage(ImageSource.camera),
                      label: const Text('ক্যামেরা'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF4ADE80),
                        side: const BorderSide(color: Color(0xFF16A34A)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _proofNotesController,
                  decoration: InputDecoration(
                    hintText: 'প্রুফ নোট / আইডি / ব্যবহারকারীর নাম (ঐচ্ছিক)',
                    hintStyle: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  icon: _isSubmittingProof
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isSubmittingProof ? null : _submitAppsProof,
                  label: Text(
                    _isSubmittingProof
                        ? 'প্রুফ আপলোড হচ্ছে...'
                        : 'প্রুফ জমা দিন (Submit Proof)',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.telegram, color: Color(0xFF0088CC), size: 22),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF0088CC), width: 1.5),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _openTelegramProof,
                  label: const Text(
                    'টেলিগ্রামে প্রুফ দিন (t.me/onlineuddekta)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPendingProofCard(Map<String, dynamic> attempt) {
    DateTime? payoutAt;
    if (attempt['payoutAt'] is Timestamp) {
      payoutAt = (attempt['payoutAt'] as Timestamp).toDate();
    }
    int hoursLeft = 24;
    int minutesLeft = 0;
    if (payoutAt != null) {
      final diff = payoutAt.difference(DateTime.now());
      if (diff.isNegative) {
        hoursLeft = 0;
        minutesLeft = 0;
      } else {
        hoursLeft = diff.inHours;
        minutesLeft = diff.inMinutes % 60;
      }
    }

    final screenshotUrl = attempt['screenshotUrl']?.toString();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.accent.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  color: AppTheme.accent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status: Pending (পেন্ডিং)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppTheme.accent,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'আপনার প্রুফ সফলভাবে জমা হয়েছে',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.timer_outlined,
                  color: AppTheme.accent,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hoursLeft > 0 || minutesLeft > 0
                        ? '২৪ ঘন্টার মধ্যে অ্যাপ্রুভ হবে: আর $hoursLeft ঘন্টা $minutesLeft মিনিট বাকি'
                        : 'রিভিউ প্রক্রিয়া সম্পন্ন হচ্ছে...',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (screenshotUrl != null && screenshotUrl.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    screenshotUrl,
                    width: 70,
                    height: 70,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.broken_image, size: 40),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'জমা দেওয়া স্ক্রিনশট প্রুফ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(
                          Icons.visibility,
                          size: 16,
                          color: AppTheme.primaryLight,
                        ),
                        label: const Text(
                          'বড় করে দেখুন',
                          style: TextStyle(
                            color: AppTheme.primaryLight,
                            fontSize: 12,
                          ),
                        ),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => Dialog(
                              backgroundColor: Colors.transparent,
                              insetPadding: const EdgeInsets.all(16),
                              child: Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.network(
                                      screenshotUrl,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const CircleAvatar(
                                      backgroundColor: Colors.black87,
                                      child: Icon(
                                        Icons.close,
                                        color: Colors.white,
                                      ),
                                    ),
                                    onPressed: () => Navigator.pop(context),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.telegram, color: Color(0xFF0088CC), size: 20),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF0088CC)),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _openTelegramProof,
            label: const Text(
              'টেলিগ্রাম গ্রুপে মেসেজ দিন (t.me/onlineuddekta)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF38BDF8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovedProofCard(Map<String, dynamic> attempt) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF16A34A).withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A).withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF4ADE80),
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Status: Approved (অ্যাপ্রুভড)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF4ADE80),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '+${campaign.rewardCoin} Cent আপনার অ্যাকাউন্টে যোগ হয়েছে!',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectedProofCard(Map<String, dynamic> attempt) {
    final reason = attempt['rejectReason']?.toString() ?? 'প্রুফ সঠিক নয়';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cancel_outlined,
                  color: Colors.redAccent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Status: Rejected (বাতিল করা হয়েছে)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.redAccent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'কারণ: $reason',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('আবার নতুন করে প্রুফ দিন'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: AppTheme.border),
            ),
            onPressed: () {
              setState(() {
                _existingAttempt = null;
                _proofImageFile = null;
                _appLinkOpened = true;
              });
            },
          ),
        ],
      ),
    );
  }

  void _verifyTask() async {
    final userId = AuthService().currentUserId;
    if (userId == null) return;

    setState(() {
      _isVerifying = true;
    });

    await Future.delayed(const Duration(seconds: 2));
    final success = await FirestoreService().completeTask(campaign, userId);

    if (!mounted) return;

    setState(() {
      _isVerifying = false;
    });

    if (success) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          backgroundColor: AppTheme.cardBg,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: _accentForTask(),
                  size: 80,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Task Verified!',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
                ),
                const SizedBox(height: 8),
                Text(
                  'You received +${campaign.rewardCoin} coins.',
                  style: const TextStyle(
                    color: AppTheme.accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  icon: const Icon(Icons.stars_rounded, color: Color(0xFF38BDF8)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF38BDF8),
                    side: const BorderSide(color: Color(0xFF38BDF8)),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      MonetagService.openDirectLink(context: context),
                  label: const Text('স্পেশাল অফার দেখুন (Bonus Offer)'),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context); // Close dialog
                    Navigator.pop(context); // Go back to Work page
                  },
                  child: const Text('Great!'),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      setState(() {
        _taskFailed = true;
        _isTaskStarted = false;
        _isValidationReady = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentForTask();
    final lightAccent = _lightAccentForTask();
    final isApps = campaign.type.toLowerCase().contains('apps');
    final isYouTube =
        campaign.type.toLowerCase().contains('youtube') ||
        campaign.link.contains('youtube') ||
        campaign.link.contains('youtu.be');
    final ytVideoId = isYouTube ? _getYouTubeId(campaign.link) : null;

    final isFacebook =
        campaign.type.toLowerCase().contains('facebook') ||
        campaign.link.contains('facebook.com') ||
        campaign.link.contains('fb.watch') ||
        campaign.link.contains('fb.gg');

    final hasStats =
        (isYouTube || isFacebook) &&
        (campaign.views != null ||
            campaign.likes != null ||
            campaign.comments != null);

    return Scaffold(
      appBar: AppBar(title: const Text('Task Details')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isFacebook) ...[
              Text(
                'Facebook Reel Preview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _isTaskStarted ? null : _startTask,
                child: Container(
                  height: 200,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.border),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF1877F2), // Facebook Blue
                        Color(0xFF0C3D7E), // Darker Facebook Blue
                      ],
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: 0.15,
                        child: const Icon(
                          Icons.video_library_rounded,
                          size: 120,
                          color: Colors.white,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 15,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Color(0xFF1877F2),
                          size: 36,
                        ),
                      ),
                      Positioned(
                        bottom: 16,
                        left: 16,
                        right: 16,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.slideshow_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Watch Facebook Reel',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.4),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${campaign.stayTime}s Required',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (isYouTube) ...[
              Text(
                'Video Preview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _isTaskStarted ? null : _startTask,
                child: Container(
                  height: 200,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.border),
                    image: ytVideoId != null
                        ? DecorationImage(
                            image: NetworkImage(
                              'https://img.youtube.com/vi/$ytVideoId/hqdefault.jpg',
                            ),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withOpacity(0.3),
                              Colors.black.withOpacity(0.7),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withOpacity(0.5),
                              blurRadius: 15,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                      Positioned(
                        bottom: 16,
                        left: 16,
                        right: 16,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.play_circle_fill,
                                  color: Colors.red,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Watch on YouTube',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${campaign.stayTime}s Required',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (hasStats) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (campaign.views != null) ...[
                      _buildStatItem(
                        Icons.remove_red_eye_outlined,
                        campaign.views!,
                        'Views',
                      ),
                    ],
                    if (campaign.views != null &&
                        (campaign.likes != null || campaign.comments != null))
                      _buildStatDivider(),
                    if (campaign.likes != null) ...[
                      _buildStatItem(
                        Icons.thumb_up_outlined,
                        campaign.likes!,
                        'Likes',
                      ),
                    ],
                    if (campaign.likes != null && campaign.comments != null)
                      _buildStatDivider(),
                    if (campaign.comments != null) ...[
                      _buildStatItem(
                        Icons.chat_bubble_outline_rounded,
                        campaign.comments!,
                        'Comments',
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            // Details Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: isApps
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF123522), Color(0xFF101D2B)],
                      )
                    : AppTheme.cardGradient,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isApps ? accent.withOpacity(0.55) : AppTheme.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          campaign.type,
                          style: TextStyle(
                            color: lightAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    campaign.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.monetization_on,
                                color: AppTheme.accent,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '+${campaign.rewardCoin} Cent',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isApps) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.timer_outlined, color: lightAccent),
                                const SizedBox(height: 4),
                                Text(
                                  '${campaign.stayTime} Seconds',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: lightAccent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // Instructions
            Text(
              'Campaign Instructions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.border),
              ),
              child: Text(
                campaign.instruction,
                style: const TextStyle(height: 1.5, fontSize: 14),
              ),
            ),
            const SizedBox(height: 32),
            // Interaction State Interface
            if (_isVerifying) ...[
              const Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Processing...'),
                  ],
                ),
              ),
            ] else if (isApps) ...[
              _buildAppsWorkSection(),
            ] else if (_isValidationReady) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.verified),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondary,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _verifyTask,
                label: const Text('Verify & Claim Coins'),
              ),
            ] else if (_isTaskStarted) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.withOpacity(0.2)),
                ),
                child: Column(
                  children: [
                    Text(
                      'STAY IN EXTERNAL APP',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: lightAccent,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Timer: $_timeLeft seconds remaining',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(color: accent),
                    const SizedBox(height: 16),
                    const Text(
                      'Do NOT return to this app or close it before the timer completes, otherwise the task will fail.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (_taskFailed) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.redAccent.withOpacity(0.3),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.redAccent),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Task Failed! You returned too early. Please try again.',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ElevatedButton.icon(
                icon: const Icon(Icons.open_in_new),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _startTask,
                label: const Text('Start Task'),
              ),
            ],
            const SizedBox(height: 24),
            const AdMobBanner(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
