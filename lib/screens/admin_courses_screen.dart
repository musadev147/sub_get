import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/theme.dart';

class AdminCoursesScreen extends StatefulWidget {
  const AdminCoursesScreen({super.key});

  @override
  State<AdminCoursesScreen> createState() => _AdminCoursesScreenState();
}

class _AdminCoursesScreenState extends State<AdminCoursesScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _thumbnailController = TextEditingController();
  final _picker = ImagePicker();
  bool _checkingAdmin = true;
  bool _isAdmin = false;
  XFile? _videoFile;
  bool _uploading = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    AuthService()
        .isCurrentUserAdmin()
        .then((isAdmin) {
          if (!mounted) return;
          setState(() {
            _isAdmin = isAdmin;
            _checkingAdmin = false;
          });
        })
        .catchError((_) {
          if (!mounted) return;
          setState(() => _checkingAdmin = false);
        });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _thumbnailController.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final file = await _picker.pickVideo(source: ImageSource.gallery);
    if (file != null && mounted) setState(() => _videoFile = file);
  }

  Future<void> _uploadVideo() async {
    final title = _titleController.text.trim();
    final file = _videoFile;
    if (title.isEmpty || file == null) {
      _showMessage('Enter a course title and choose a video file.');
      return;
    }

    final fileSize = await file.length();
    if (fileSize > 500 * 1024 * 1024) {
      _showMessage('Video file must be smaller than 500 MB.');
      return;
    }

    setState(() {
      _uploading = true;
      _progress = 0;
    });

    final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath =
        'course_videos/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final reference = FirebaseStorage.instance.ref(storagePath);
    final task = reference.putFile(
      File(file.path),
      SettableMetadata(contentType: file.mimeType ?? 'video/mp4'),
    );
    final progressSubscription = task.snapshotEvents.listen((snapshot) {
      if (!mounted || snapshot.totalBytes == 0) return;
      setState(
        () => _progress = snapshot.bytesTransferred / snapshot.totalBytes,
      );
    });

    try {
      await task;
      final videoUrl = await reference.getDownloadURL();
      await FirebaseFirestore.instance.collection('course_videos').add({
        'title': title,
        'description': _descriptionController.text.trim(),
        'thumbnailUrl': _thumbnailController.text.trim(),
        'videoUrl': videoUrl,
        'storagePath': storagePath,
        'isPublished': true,
        'createdBy': FirebaseAuth.instance.currentUser!.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      _titleController.clear();
      _descriptionController.clear();
      _thumbnailController.clear();
      setState(() => _videoFile = null);
      _showMessage('Course uploaded and published.');
    } catch (error) {
      _showMessage('Upload failed: $error');
    } finally {
      await progressSubscription.cancel();
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteCourse(DocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      final storagePath = doc.data()?['storagePath']?.toString();
      if (storagePath != null && storagePath.isNotEmpty) {
        await FirebaseStorage.instance.ref(storagePath).delete();
      }
      await doc.reference.delete();
      _showMessage('Course removed.');
    } catch (error) {
      _showMessage('Could not remove course: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage Courses')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage Courses')),
        body: const Center(child: Text('Admin access is required.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Manage Courses')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppTheme.cardGradient,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Upload a course video',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Course title',
                    prefixIcon: Icon(Icons.title_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    prefixIcon: Icon(Icons.description_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _thumbnailController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Thumbnail URL (optional)',
                    prefixIcon: Icon(Icons.image_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickVideo,
                  icon: const Icon(Icons.video_library_outlined),
                  label: Text(_videoFile?.name ?? 'Choose video from device'),
                ),
                if (_uploading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: _progress),
                  const SizedBox(height: 6),
                  Text(
                    '${(_progress * 100).round()}% uploaded',
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _uploading ? null : _uploadVideo,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    _uploading ? 'Uploading...' : 'Upload and Publish',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Published courses',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('course_videos')
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load courses: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!.docs;
              if (docs.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'No uploaded courses yet.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                );
              }
              return Column(
                children: docs.map((doc) {
                  final data = doc.data();
                  return Card(
                    color: AppTheme.cardBg,
                    child: ListTile(
                      leading: const Icon(
                        Icons.video_library_rounded,
                        color: AppTheme.primaryLight,
                      ),
                      title: Text(data['title']?.toString() ?? 'Untitled'),
                      subtitle: Text(
                        data['description']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete course',
                        onPressed: () => _deleteCourse(doc),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.redAccent,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
