import 'package:flutter/material.dart';

class WorkDetailData {
  final String id;
  final String title;
  final String owner;
  final int year;
  final String category;
  final List<String> tags;
  final String description;
  final String? posterUrl;
  final String? youtubeUrl;
  final String? demoUrl;
  final IconData previewIcon;
  final String previewLabel;
  final int viewCount;
  final String roomStatus;
  final String roomDescription;

  const WorkDetailData({
    this.id = '',
    required this.title,
    required this.owner,
    this.year = 2026,
    required this.category,
    required this.tags,
    required this.description,
    this.posterUrl,
    this.youtubeUrl,
    this.demoUrl,
    required this.previewIcon,
    required this.previewLabel,
    this.viewCount = 0,
    this.roomStatus = 'Segera Hadir',
    this.roomDescription = 'Pratinjau ruang karya sedang dikembangkan.',
  });

  factory WorkDetailData.fromJson(
    Map<String, dynamic> json, {
    required Uri apiBaseUri,
  }) {
    final category = _displayCategory(
      (json['category'] ?? 'Lainnya').toString(),
    );
    final rawTags = json['tags'];
    final tags = rawTags is List
        ? rawTags
              .map((tag) => tag.toString())
              .where((tag) => tag.isNotEmpty)
              .toList()
        : <String>[];
    final rawYear = json['year'];
    final parsedYear = rawYear is int ? rawYear : int.tryParse('$rawYear') ?? 0;

    return WorkDetailData(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Karya tanpa judul').toString(),
      owner: (json['study_program'] ?? 'Program studi').toString(),
      year: parsedYear > 0 ? parsedYear : DateTime.now().year,
      category: category,
      tags: tags,
      description: (json['description'] ?? '').toString(),
      posterUrl: _resolveAssetUrl(json['poster_url'], apiBaseUri),
      youtubeUrl: _optionalString(json['youtube_url']),
      demoUrl: _optionalString(json['demo_url']),
      previewIcon: _categoryIcon(category),
      previewLabel: 'Poster karya mahasiswa',
      viewCount: (json['view_count'] as num?)?.toInt() ?? 0,
    );
  }
}

String _displayCategory(String value) {
  switch (value.trim().toLowerCase()) {
    case 'internet of things':
    case 'iot':
      return 'IoT & Hardware';
    case 'data science':
      return 'AI & Data';
    case 'mobile development':
      return 'Mobile App';
    default:
      return value;
  }
}

IconData _categoryIcon(String category) {
  switch (category) {
    case 'IoT & Hardware':
      return Icons.sensors_rounded;
    case 'AI & Data':
      return Icons.psychology_outlined;
    case 'Mobile App':
      return Icons.phone_iphone_rounded;
    case 'Web Development':
      return Icons.language_rounded;
    case 'UI/UX Design':
      return Icons.design_services_outlined;
    case 'Game Development':
      return Icons.sports_esports_outlined;
    default:
      return Icons.grid_view_rounded;
  }
}

String? _optionalString(dynamic value) {
  final result = value?.toString().trim() ?? '';
  return result.isEmpty ? null : result;
}

String? _resolveAssetUrl(dynamic value, Uri apiBaseUri) {
  final path = _optionalString(value);
  if (path == null) return null;

  final parsed = Uri.tryParse(path);
  if (parsed != null && parsed.hasScheme) return path;

  final normalizedPath = path.replaceAll('\\', '/');
  final relativePath = normalizedPath.startsWith('/')
      ? normalizedPath.substring(1)
      : normalizedPath;
  return apiBaseUri
      .resolve('/api/media?path=${Uri.encodeQueryComponent(relativePath)}')
      .toString();
}

class WorkDetailResult {
  final bool isSaved;
  final bool isLiked;
  final bool isDeleted;

  const WorkDetailResult({
    required this.isSaved,
    required this.isLiked,
    this.isDeleted = false,
  });
}
