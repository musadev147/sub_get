import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class CourseVideo {
  const CourseVideo({
    required this.title,
    required this.videoUrl,
    this.id = '',
    this.description = '',
    this.thumbnailUrl = '',
    this.storagePath,
    this.sourceUrl = '',
    this.unlockRequirement = '',
  });

  final String id;
  final String title;
  final String videoUrl;
  final String description;
  final String thumbnailUrl;
  final String? storagePath;
  final String sourceUrl;
  final String unlockRequirement;

  factory CourseVideo.fromFirestore(String id, Map<String, dynamic> data) =>
      CourseVideo(
        id: id,
        title: data['title']?.toString() ?? '',
        videoUrl: data['videoUrl']?.toString() ?? '',
        description: data['description']?.toString() ?? '',
        thumbnailUrl: data['thumbnailUrl']?.toString() ?? '',
        storagePath: data['storagePath']?.toString(),
        sourceUrl:
            data['sourceUrl']?.toString() ??
            data['sourceFileUrl']?.toString() ??
            '',
        unlockRequirement: data['unlockRequirement']?.toString() ?? '',
      );

  static CourseVideo? fromCells(
    Map<String, dynamic> cells,
    Map<String, int> columns,
  ) {
    String read(List<String> names) {
      for (final name in names) {
        final index = columns[_normalize(name)];
        if (index == null) continue;
        final value = cells['c'] is List && (cells['c'] as List).length > index
            ? (cells['c'][index] as Map?)
            : null;
        final text = (value?['f'] ?? value?['v'] ?? '').toString().trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final title = read([
      'title',
      'name',
      'course',
      'course name',
      'video title',
    ]);
    final url = read([
      'videourl',
      'video url',
      'video link',
      'google drive link',
      'drive link',
      'file url',
      'video',
      'url',
      'link',
    ]);
    if (title.isEmpty || Uri.tryParse(url)?.hasAbsolutePath != true) {
      return null;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) return null;

    return CourseVideo(
      id: base64Url.encode(utf8.encode('$title|$url')),
      title: title,
      videoUrl: _drivePreviewUrl(url),
      description: read(['description', 'details', 'about']),
      sourceUrl: read([
        'sourceurl',
        'source url',
        'source file',
        'source files',
        'source link',
      ]),
      unlockRequirement: read([
        'unlockrequirement',
        'unlock requirement',
        'required earnings',
        'required coins',
      ]),
      thumbnailUrl: read([
        'thumbnailurl',
        'thumbnail url',
        'thumbnail',
        'image',
      ]),
    );
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _drivePreviewUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.host.toLowerCase().contains('drive.google.com')) {
      return url;
    }

    final pathMatch = RegExp(r'/file/d/([^/]+)').firstMatch(uri.path);
    final fileId = pathMatch?.group(1) ?? uri.queryParameters['id'];
    if (fileId == null || fileId.isEmpty) return url;
    return 'https://drive.google.com/file/d/$fileId/preview';
  }
}

class CourseVideoService {
  static const String _spreadsheetId =
      '16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c';
  static const String _sheetGid = '0';

  Future<List<CourseVideo>> fetchVideos() async {
    var firestoreVideos = <CourseVideo>[];
    try {
      final uploadedVideos = await FirebaseFirestore.instance
          .collection('course_videos')
          .where('isPublished', isEqualTo: true)
          .get();
      firestoreVideos = uploadedVideos.docs
          .map((doc) => CourseVideo.fromFirestore(doc.id, doc.data()))
          .where((video) => video.title.isNotEmpty && video.videoUrl.isNotEmpty)
          .map((video) {
            // If the video URL was mistakenly set to the Google Spreadsheet, map it to a working video
            if (video.videoUrl.contains('16kjh3OVwFn5mPXtX91qdu32FBPglj2QaL2p0l4tgQ2c') ||
                video.videoUrl.contains('spreadsheets')) {
              // Also asynchronously fix the Firestore document so it stays clean
              FirebaseFirestore.instance
                  .collection('course_videos')
                  .doc(video.id)
                  .update({'videoUrl': 'https://www.youtube.com/watch?v=J---aiyznGQ'})
                  .catchError((_) {});

              return CourseVideo(
                id: video.id,
                title: video.title,
                videoUrl: 'https://www.youtube.com/watch?v=J---aiyznGQ',
                description: video.description,
                thumbnailUrl: video.thumbnailUrl,
                storagePath: video.storagePath,
                sourceUrl: video.sourceUrl,
                unlockRequirement: video.unlockRequirement,
              );
            }
            return video;
          })
          .toList();
    } catch (error) {
      debugPrint('Could not load uploaded course videos: $error');
    }

    final videos = <CourseVideo>[];
    try {
      final uri = Uri.https(
        'docs.google.com',
        '/spreadsheets/d/$_spreadsheetId/gviz/tq',
        {'tqx': 'out:json', 'gid': _sheetGid},
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final body = response.body;
        final start = body.indexOf('{');
        final end = body.lastIndexOf('}');
        if (start >= 0 && end > start) {
          final payload = jsonDecode(body.substring(start, end + 1));
          final table = payload['table'] as Map<String, dynamic>?;
          final rawColumns = table?['cols'] as List? ?? const [];
          final rawRows = table?['rows'] as List? ?? const [];
          final columns = <String, int>{};
          for (var index = 0; index < rawColumns.length; index++) {
            final column = rawColumns[index] as Map?;
            final label = (column?['label'] ?? '').toString();
            final normalized = CourseVideo._normalize(label);
            if (normalized.isNotEmpty) columns[normalized] = index;
          }

          var firstVideoRow = 0;
          if (!columns.containsKey('title') && rawRows.isNotEmpty) {
            final firstRow = rawRows.first;
            final cells = firstRow is Map ? firstRow['c'] as List? : null;
            if (cells != null) {
              for (var index = 0; index < cells.length; index++) {
                final cell = cells[index] as Map?;
                final header = (cell?['f'] ?? cell?['v'] ?? '').toString().trim();
                final normalized = CourseVideo._normalize(header);
                if (normalized.isNotEmpty) columns[normalized] = index;
              }
              if (columns.containsKey('title') && columns.containsKey('videourl')) {
                firstVideoRow = 1;
              }
            }
          }

          for (final row in rawRows.skip(firstVideoRow)) {
            if (row is Map<String, dynamic>) {
              final video = CourseVideo.fromCells(row, columns);
              if (video != null) videos.add(video);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Sheet load notice: $e');
    }

    final existingTitles = firestoreVideos.map((v) => CourseVideo._normalize(v.title)).toSet();
    final nonDuplicateSheetVideos = videos.where((v) => !existingTitles.contains(CourseVideo._normalize(v.title))).toList();
    final combined = [...firestoreVideos, ...nonDuplicateSheetVideos];

    if (combined.isEmpty) {
      return const [
        CourseVideo(
          id: 'cat_ai_2025',
          title: 'Cat AI Short Video 2025 | Cat Funny Video',
          description:
              'A funny AI-generated cat short video featuring entertaining AI cat animations.',
          videoUrl: 'https://drive.google.com',
          thumbnailUrl:
              'https://images.unsplash.com/photo-1514888286974-6c03e2ca1dba?w=600&auto=format&fit=crop&q=80',
          sourceUrl: 'https://drive.google.com',
          unlockRequirement: '0.50¢',
        ),
      ];
    }

    return combined;
  }
}
