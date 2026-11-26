import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/theme.dart';

// Helper to seed the initial course from the sheet if Firestore collection is empty
Future<void> seedDefaultCoursesIfEmpty() async {
  try {
    final snapshot = await FirebaseFirestore.instance
        .collection('course_videos')
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) {
      await FirebaseFirestore.instance.collection('course_videos').add({
        'title': 'Cat AI Short Video 2025 | Cat Funny Video',
        'description':
            'A funny AI-generated cat short video featuring entertaining AI cat animations.',
        'videoUrl':
            'https://www.youtube.com/watch?v=J---aiyznGQ',
        'thumbnailUrl':
            'https://images.unsplash.com/photo-1514888286974-6c03e2ca1dba?w=600&auto=format&fit=crop&q=80',
        'sourceUrl': 'https://drive.google.com',
        'unlockRequirement': '0.50¢',
        'isPublished': true,
        'createdBy': FirebaseAuth.instance.currentUser?.uid ?? 'admin',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      // Fix any existing seeded course that accidentally had the spreadsheet URL as videoUrl
      final query = await FirebaseFirestore.instance
          .collection('course_videos')
          .get();
      for (final doc in query.docs) {
        final vUrl = doc.data()['videoUrl']?.toString() ?? '';
        if (vUrl.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c') ||
            vUrl.contains('spreadsheets')) {
          await doc.reference.update({
            'videoUrl': 'https://www.youtube.com/watch?v=J---aiyznGQ',
          });
        }
      }
    }
  } catch (_) {}
}

Future<void> confirmDeleteCourse(
  BuildContext context,
  DocumentSnapshot<Map<String, dynamic>> doc,
) async {
  final data = doc.data();
  final title = data?['title']?.toString() ?? 'this course';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppTheme.cardBg,
      title: const Text('Delete Course?'),
      content: Text('Are you sure you want to delete "$title"? This action cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    try {
      final storagePath = data?['storagePath']?.toString();
      if (storagePath != null && storagePath.isNotEmpty) {
        try {
          await FirebaseStorage.instance.ref(storagePath).delete();
        } catch (_) {}
      }
      await doc.reference.delete();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('কোর্স সফলভাবে ডিলিট করা হয়েছে।'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete: $e')),
        );
      }
    }
  }
}

class AdminCoursesScreen extends StatefulWidget {
  const AdminCoursesScreen({super.key});

  @override
  State<AdminCoursesScreen> createState() => _AdminCoursesScreenState();
}

class _AdminCoursesScreenState extends State<AdminCoursesScreen> {
  bool _checkingAdmin = true;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    final isAdmin = await AuthService().isCurrentUserAdmin() ||
        AuthService().isAdminAccount;
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
      _checkingAdmin = false;
    });

    if (isAdmin) {
      await seedDefaultCoursesIfEmpty();
    }
  }

  void _openUploadScreen({DocumentSnapshot<Map<String, dynamic>>? existingDoc}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseUploadScreen(courseDoc: existingDoc),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Course Management')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Course Management')),
        body: const Center(child: Text('Admin access is required.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Course Management (কোর্স পরিচালনা)'),
        actions: [
          IconButton(
            tooltip: 'Add Course',
            icon: const Icon(Icons.add_circle, color: Color(0xFF6B48FF), size: 28),
            onPressed: () => _openUploadScreen(),
          ),
        ],
      ),
      body: CoursesAdminView(
        onAddCourse: () => _openUploadScreen(),
        onEditCourse: (doc) => _openUploadScreen(existingDoc: doc),
        onDeleteCourse: (doc) => confirmDeleteCourse(context, doc),
      ),
    );
  }
}

class CoursesAdminView extends StatefulWidget {
  final VoidCallback onAddCourse;
  final ValueChanged<DocumentSnapshot<Map<String, dynamic>>> onEditCourse;
  final ValueChanged<DocumentSnapshot<Map<String, dynamic>>> onDeleteCourse;

  const CoursesAdminView({
    super.key,
    required this.onAddCourse,
    required this.onEditCourse,
    required this.onDeleteCourse,
  });

  @override
  State<CoursesAdminView> createState() => _CoursesAdminViewState();
}

class _CoursesAdminViewState extends State<CoursesAdminView> {
  @override
  void initState() {
    super.initState();
    seedDefaultCoursesIfEmpty();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF6B48FF),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.cloud_upload_rounded),
                  label: const Text(
                    'নতুন কোর্স আপলোড করুন (Upload Course)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  onPressed: widget.onAddCourse,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('course_videos')
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Error: ${snapshot.error}',
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                );
              }

              final docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.school_outlined,
                          size: 64,
                          color: AppTheme.textSecondary.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'এখনও কোনো কোর্স নেই',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ওপরের "নতুন কোর্স আপলোড করুন" বাটনে ট্যাপ করে আপনার প্রথম কোর্সটি যুক্ত করুন।',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6B48FF),
                          ),
                          onPressed: () async {
                            await seedDefaultCoursesIfEmpty();
                            if (context.mounted) {
                              widget.onAddCourse();
                            }
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Add Course Now'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final data = doc.data();

                  final title = data['title']?.toString() ?? 'Untitled Course';
                  final description = data['description']?.toString() ?? '';
                  final thumbnailUrl = data['thumbnailUrl']?.toString() ?? '';
                  final unlockReq = data['unlockRequirement']?.toString() ?? '0.50¢';
                  final isPublished = data['isPublished'] != false;
                  final videoUrl = data['videoUrl']?.toString() ?? '';
                  final sourceUrl = data['sourceUrl']?.toString() ??
                      data['sourceFileUrl']?.toString() ??
                      '';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  width: 72,
                                  height: 72,
                                  color: AppTheme.primary.withValues(alpha: 0.2),
                                  child: thumbnailUrl.isNotEmpty
                                      ? Image.network(
                                          thumbnailUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.school,
                                            color: AppTheme.primaryLight,
                                            size: 32,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.school,
                                          color: AppTheme.primaryLight,
                                          size: 32,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (description.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        description,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.textSecondary,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6B48FF).withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Unlock: ${unlockReq.isEmpty ? '0.50¢' : unlockReq}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF9D84FF),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (videoUrl.contains('drive.google.com') ||
                                  videoUrl.contains('/file/d/'))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF16A34A).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    '📁 Video: Drive Link',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF4ADE80),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              if (sourceUrl.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    '🔗 Drive/Source Link: Set',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.lightBlueAccent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isPublished
                                      ? Colors.green.withValues(alpha: 0.15)
                                      : Colors.grey.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isPublished ? '● Published' : '○ Hidden',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isPublished ? Colors.green : Colors.grey,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20, color: AppTheme.border),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFF6B48FF)),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.edit_rounded, size: 16),
                                label: const Text('এডিট (Edit)'),
                                onPressed: () => widget.onEditCourse(doc),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.redAccent,
                                  side: const BorderSide(color: Colors.redAccent),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                label: const Text('ডিলিট'),
                                onPressed: () => widget.onDeleteCourse(doc),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class CourseUploadScreen extends StatefulWidget {
  final DocumentSnapshot<Map<String, dynamic>>? courseDoc;

  const CourseUploadScreen({super.key, this.courseDoc});

  @override
  State<CourseUploadScreen> createState() => _CourseUploadScreenState();
}

class _CourseUploadScreenState extends State<CourseUploadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _videoUrlController = TextEditingController();
  final _thumbnailController = TextEditingController();
  final _sourceUrlController = TextEditingController();
  final _unlockRequirementController = TextEditingController();

  bool _isPublished = true;
  bool _isSaving = false;
  bool _isUploadingVideo = false;
  double _uploadProgress = 0;
  final _picker = ImagePicker();

  bool get _isEditing => widget.courseDoc != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final data = widget.courseDoc!.data() ?? {};
      _titleController.text = data['title']?.toString() ?? '';
      _descriptionController.text = data['description']?.toString() ?? '';
      _videoUrlController.text = data['videoUrl']?.toString() ?? '';
      _thumbnailController.text = data['thumbnailUrl']?.toString() ?? '';
      _sourceUrlController.text = data['sourceUrl']?.toString() ??
          data['sourceFileUrl']?.toString() ??
          '';
      _unlockRequirementController.text =
          data['unlockRequirement']?.toString() ?? '0.50¢';
      _isPublished = data['isPublished'] != false;
    } else {
      _unlockRequirementController.text = '0.50¢';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _videoUrlController.dispose();
    _thumbnailController.dispose();
    _sourceUrlController.dispose();
    _unlockRequirementController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadVideoFile() async {
    final file = await _picker.pickVideo(source: ImageSource.gallery);
    if (file == null) return;

    final length = await file.length();
    if (length > 500 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Video file must be under 500MB.')),
        );
      }
      return;
    }

    setState(() {
      _isUploadingVideo = true;
      _uploadProgress = 0;
    });

    final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath =
        'course_videos/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ref = FirebaseStorage.instance.ref(storagePath);
    final task = ref.putFile(
      File(file.path),
      SettableMetadata(contentType: file.mimeType ?? 'video/mp4'),
    );

    final sub = task.snapshotEvents.listen((snap) {
      if (!mounted || snap.totalBytes == 0) return;
      setState(() => _uploadProgress = snap.bytesTransferred / snap.totalBytes);
    });

    try {
      await task;
      final downloadUrl = await ref.getDownloadURL();
      if (mounted) {
        setState(() {
          _videoUrlController.text = downloadUrl;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ভিডিও সফলভাবে আপলোড হয়েছে!'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      await sub.cancel();
      if (mounted) setState(() => _isUploadingVideo = false);
    }
  }

  Future<void> _pickThumbnailImage() async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;

    try {
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = 'course_thumbnails/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final ref = FirebaseStorage.instance.ref(path);
      await ref.putFile(File(file.path));
      final url = await ref.getDownloadURL();
      if (mounted) {
        setState(() => _thumbnailController.text = url);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('থাম্বনেইল ইমেজ যুক্ত হয়েছে!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $e')),
        );
      }
    }
  }

  Future<void> _pasteTo(TextEditingController controller) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      setState(() => controller.text = data.text!.trim());
    }
  }

  Future<void> _saveCourse() async {
    if (!_formKey.currentState!.validate()) return;

    final title = _titleController.text.trim();
    final videoUrl = _videoUrlController.text.trim();

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a course title')),
      );
      return;
    }

    if (videoUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a video URL or upload a video')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final payload = {
        'title': title,
        'description': _descriptionController.text.trim(),
        'videoUrl': videoUrl,
        'thumbnailUrl': _thumbnailController.text.trim(),
        'sourceUrl': _sourceUrlController.text.trim(),
        'unlockRequirement': _unlockRequirementController.text.trim().isEmpty
            ? '0.50¢'
            : _unlockRequirementController.text.trim(),
        'isPublished': _isPublished,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (_isEditing) {
        await widget.courseDoc!.reference.update(payload);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('কোর্স সফলভাবে আপডেট করা হয়েছে! 🎉'),
              backgroundColor: Color(0xFF16A34A),
            ),
          );
        }
      } else {
        payload['createdBy'] = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
        payload['createdAt'] = FieldValue.serverTimestamp();
        await FirebaseFirestore.instance.collection('course_videos').add(payload);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('নতুন কোর্স সফলভাবে আপলোড করা হয়েছে! 🎉'),
              backgroundColor: Color(0xFF16A34A),
            ),
          );
        }
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save course: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Course (কোর্স এডিট)' : 'Upload Course (কোর্স আপলোড)',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6B48FF), Color(0xFF4A2FD2)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.school, color: Colors.white, size: 32),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing ? 'কোর্সের তথ্য পরিবর্তন করুন' : 'নতুন কোর্স আপলোড করুন',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'গুগল ড্রাইভ লিংক বা ফাইল দিয়ে কোর্স তৈরি করুন',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Course Title
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Course Title (কোর্সের নাম)*',
                  hintText: 'e.g. Cat AI Short Video 2025 | Cat Funny Video',
                  prefixIcon: Icon(Icons.title_rounded),
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Title is required' : null,
              ),
              const SizedBox(height: 16),
              // Description
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (কোর্সের বিবরণ)',
                  hintText: 'এই কোর্সে কি শেখানো হয়েছে বা বিস্তারিত বিবরণ...',
                  prefixIcon: Icon(Icons.description_outlined),
                ),
              ),
              const SizedBox(height: 16),
              // Video URL (Google Drive / YouTube / MP4)
              TextFormField(
                controller: _videoUrlController,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Video URL (Google Drive / YouTube / MP4)*',
                  hintText: 'https://drive.google.com/file/d/.../view',
                  prefixIcon: const Icon(Icons.video_library_outlined),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste, color: AppTheme.accent),
                    tooltip: 'Paste from clipboard',
                    onPressed: () => _pasteTo(_videoUrlController),
                  ),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Video URL is required';
                  if (val.contains('docs.google.com/spreadsheets') ||
                      val.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c')) {
                    return 'এটি এক্সেল শিট লিংক, ভিডিও লিংক নয়! দয়া করে ইউটিউব বা ড্রাইভ ভিডিও লিংক দিন।';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              if (_videoUrlController.text.contains('docs.google.com/spreadsheets') ||
                  _videoUrlController.text.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c')) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 16),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '⚠️ এটি গুগল এক্সেল শিট লিংক! কোর্সে ভিডিও চালু হওয়ার জন্য গুগল ড্রাইভ ভিডিও বা ইউটিউব ভিডিও লিংক দিন।',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ] else if (_videoUrlController.text.contains('youtu')) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, color: Colors.redAccent, size: 16),
                      SizedBox(width: 6),
                      Text(
                        '✅ YouTube Video Link Detected (অ্যাপে সরাসরি চলবে)',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ] else if (_videoUrlController.text.contains('drive.google.com') ||
                  _videoUrlController.text.contains('/file/d/')) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 16),
                      SizedBox(width: 6),
                      Text(
                        '✅ Google Drive Video Link Detected (অ্যাপে প্লে হবে)',
                        style: TextStyle(
                          color: Color(0xFF16A34A),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: _isUploadingVideo ? null : _pickAndUploadVideoFile,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('বা ফোন গ্যালারি থেকে সরাসরি ভিডিও আপলোড করুন'),
              ),
              if (_isUploadingVideo) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _uploadProgress),
                const SizedBox(height: 4),
                Text(
                  '${(_uploadProgress * 100).round()}% uploaded',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
              ],
              const SizedBox(height: 16),
              // Drive link / Source Files URL
              TextFormField(
                controller: _sourceUrlController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'Drive link / Source Files (ড্রাইভ লিংক বা সোর্স ফাইল)',
                  hintText: 'https://drive.google.com/...',
                  prefixIcon: const Icon(Icons.folder_open_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste, color: AppTheme.accent),
                    tooltip: 'Paste',
                    onPressed: () => _pasteTo(_sourceUrlController),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'ইউজাররা কোর্সের কার্ডের নিচে "Drive link" বাটনে ট্যাপ করলে এই লিংকটি ওপেন হবে।',
                style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 16),
              // Thumbnail URL
              TextFormField(
                controller: _thumbnailController,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Thumbnail Image URL (থাম্বনেইল ইমেজ লিংক)',
                  hintText: 'https://images.unsplash.com/... or https://...',
                  prefixIcon: const Icon(Icons.image_outlined),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.content_paste, color: AppTheme.accent),
                        tooltip: 'Paste',
                        onPressed: () => _pasteTo(_thumbnailController),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_photo_alternate, color: AppTheme.primaryLight),
                        tooltip: 'Pick Image',
                        onPressed: _pickThumbnailImage,
                      ),
                    ],
                  ),
                ),
              ),
              if (_thumbnailController.text.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    color: Colors.black26,
                    child: Image.network(
                      _thumbnailController.text.trim(),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text(
                          'Invalid Image URL',
                          style: TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              // Unlock Requirement
              TextFormField(
                controller: _unlockRequirementController,
                decoration: const InputDecoration(
                  labelText: 'Unlock Requirement (আনলক আর্নিং রিকোয়ারমেন্ট)*',
                  hintText: '0.50¢',
                  prefixIcon: Icon(Icons.lock_open_rounded),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'ইউজারকে এই কোর্সটি দেখতে হলে কত সেন্ট আর্ন করতে হবে (ডিফল্ট: 0.50¢)।',
                style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              // Published Switch
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Published (ইউজারদের জন্য দৃশ্যমান রাখুন)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text(
                  'অন রাখলে কোর্সটি সাধারণ ইউজারদের কাছে প্রদর্শিত হবে',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                value: _isPublished,
                activeColor: const Color(0xFF6B48FF),
                onChanged: (val) => setState(() => _isPublished = val),
              ),
              const SizedBox(height: 24),
              // Submit Button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6B48FF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isSaving ? null : _saveCourse,
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded),
                label: Text(
                  _isSaving
                      ? 'Saving...'
                      : _isEditing
                          ? 'আপডেট সেভ করুন (Save Changes)'
                          : 'কোর্স আপলোড ও পাবলিশ করুন (Upload & Publish)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
