import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:url_launcher/url_launcher.dart';

class AppDetailScreen extends StatefulWidget {
  const AppDetailScreen({
    super.key,
    required this.name,
    required this.downloadUrl,
    required this.storeName,
    required this.criteria,
  });

  final String name;
  final String downloadUrl;
  final String storeName;
  final List<String> criteria;

  @override
  State<AppDetailScreen> createState() => _AppDetailScreenState();
}

class _AppDetailScreenState extends State<AppDetailScreen> {
  final _proofController = TextEditingController();
  final _criteriaController = TextEditingController();
  late List<String> _criteria;
  bool _isAdmin = false;
  bool _savingCriteria = false;
  bool _confirmed = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _criteria = widget.criteria;
    _criteriaController.text = _criteria.join('\n');
    _loadAdminSettings();
  }

  String get _appId =>
      widget.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  Future<void> _loadAdminSettings() async {
    try {
      final admin = await AuthService().isCurrentUserAdmin();
      if (mounted) setState(() => _isAdmin = admin);
    } catch (_) {}
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_tasks')
          .doc(_appId)
          .get();
      final saved = (doc.data()?['criteria'] as List?)
          ?.map((value) => value.toString())
          .where((value) => value.trim().isNotEmpty)
          .toList();
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _criteria = saved);
        _criteriaController.text = saved.join('\n');
      }
    } catch (_) {}
  }

  Future<void> _saveCriteria() async {
    final criteria = _criteriaController.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (criteria.isEmpty) return;
    setState(() => _savingCriteria = true);
    try {
      await FirebaseFirestore.instance.collection('app_tasks').doc(_appId).set({
        'appName': widget.name,
        'criteria': criteria,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) {
        setState(() => _criteria = criteria);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Criteria saved.')));
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save criteria: $error')),
        );
    } finally {
      if (mounted) setState(() => _savingCriteria = false);
    }
  }

  @override
  void dispose() {
    _proofController.dispose();
    _criteriaController.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final uri = Uri.parse(widget.downloadUrl);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the download link.')),
      );
    }
  }

  Future<void> _submit() async {
    final user = FirebaseAuth.instance.currentUser;
    final proof = _proofController.text.trim();
    if (!_confirmed || proof.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Confirm the criteria and add your completion details.',
          ),
        ),
      );
      return;
    }
    if (user == null) return;

    setState(() => _submitting = true);
    try {
      await FirebaseFirestore.instance.collection('app_verifications').add({
        'appName': widget.name,
        'userId': user.uid,
        'userEmail': user.email ?? '',
        'criteria': _criteria,
        'proof': proof,
        'status': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      _proofController.clear();
      setState(() => _confirmed = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Submitted. Your completion is pending admin review.'),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not submit for review: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Download and complete the criteria',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Download from ${widget.storeName}, then complete each item below.',
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 18),
        ..._criteria.asMap().entries.map(
          (entry) => Card(
            child: ListTile(
              leading: CircleAvatar(child: Text('${entry.key + 1}')),
              title: Text(entry.value),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _download,
          icon: const Icon(Icons.download_rounded),
          label: Text('Download from ${widget.storeName}'),
        ),
        const SizedBox(height: 20),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _confirmed,
          onChanged: (value) => setState(() => _confirmed = value ?? false),
          title: const Text('I have completed all the criteria'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        TextField(
          controller: _proofController,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Completion details for review',
            hintText:
                'Describe what you completed. Do not include your password or private login codes.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.verified_outlined),
          label: Text(_submitting ? 'Submitting…' : 'Submit for verification'),
        ),
        if (_isAdmin) ...[
          const SizedBox(height: 28),
          Text(
            'Admin: set verification criteria',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _criteriaController,
            minLines: 3,
            maxLines: 7,
            decoration: const InputDecoration(
              labelText: 'One criterion per line',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _savingCriteria ? null : _saveCriteria,
            child: Text(_savingCriteria ? 'Saving…' : 'Save criteria'),
          ),
          const SizedBox(height: 24),
          Text(
            'User submissions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('app_verifications')
                .where('appName', isEqualTo: widget.name)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return Text('Could not load submissions: ${snapshot.error}');
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.data!.docs.isEmpty)
                return const Text('No submissions yet.');
              return Column(
                children: snapshot.data!.docs.map((doc) {
                  final data = doc.data();
                  final status = data['status']?.toString() ?? 'pending';
                  return Card(
                    child: ListTile(
                      title: Text(
                        data['userEmail']?.toString().isNotEmpty == true
                            ? data['userEmail'].toString()
                            : data['userId']?.toString() ?? 'User',
                      ),
                      subtitle: Text('${data['proof'] ?? ''}\nStatus: $status'),
                      isThreeLine: true,
                      trailing: status == 'pending'
                          ? PopupMenuButton<String>(
                              onSelected: (value) => doc.reference.update({
                                'status': value,
                                'reviewedAt': FieldValue.serverTimestamp(),
                              }),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'approved',
                                  child: Text('Approve'),
                                ),
                                PopupMenuItem(
                                  value: 'rejected',
                                  child: Text('Reject'),
                                ),
                              ],
                            )
                          : null,
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ],
    ),
  );
}
