import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/work_detail_data.dart';

class WorkRepositoryException implements Exception {
  final String message;

  const WorkRepositoryException(this.message);

  @override
  String toString() => message;
}

class WorkRepository {
  static const _defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  final http.Client _client;
  final Uri apiBaseUri;

  WorkRepository({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      apiBaseUri = Uri.parse(baseUrl ?? _defaultBaseUrl);

  Future<List<WorkDetailData>> fetchApprovedWorks({
    String query = '',
    String category = 'Semua',
    int? year,
    String? studyProgram,
    List<String> tags = const [],
  }) async {
    final queryParameters = <String, String>{};
    if (query.trim().isNotEmpty) queryParameters['q'] = query.trim();
    if (category != 'Semua') queryParameters['category'] = category;
    if (year != null) queryParameters['year'] = year.toString();
    if (studyProgram != null && studyProgram.isNotEmpty) {
      queryParameters['study_program'] = studyProgram;
    }
    if (tags.isNotEmpty) queryParameters['tags'] = tags.join(',');

    final uri = apiBaseUri
        .resolve('/api/works')
        .replace(
          queryParameters: queryParameters.isEmpty ? null : queryParameters,
        );
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const WorkRepositoryException(
        'Server lama merespons. Periksa apakah API sedang berjalan.',
      );
    } on http.ClientException {
      throw const WorkRepositoryException(
        'Server API belum berjalan. Jalankan PHP API di terminal lain.',
      );
    } on Exception {
      throw const WorkRepositoryException(
        'Server API belum berjalan. Jalankan PHP API di terminal lain.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const WorkRepositoryException(
        'Respons server tidak terbaca sebagai JSON.',
      );
    }

    if (response.statusCode != 200) {
      final errorBody = decoded is Map<String, dynamic>
          ? decoded['error']
          : null;
      final message = errorBody is Map<String, dynamic>
          ? errorBody['message']?.toString()
          : null;
      throw WorkRepositoryException(
        message ?? 'Server mengembalikan status ${response.statusCode}.',
      );
    }

    if (decoded is! Map<String, dynamic> || decoded['data'] is! List) {
      throw const WorkRepositoryException(
        'Format data karya dari server tidak sesuai.',
      );
    }

    return (decoded['data'] as List)
        .whereType<Map>()
        .map(
          (row) => WorkDetailData.fromJson(
            Map<String, dynamic>.from(row),
            apiBaseUri: apiBaseUri,
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> fetchRecentTags() => _requestTagHistory('GET');

  Future<List<String>> recordRecentTags(List<String> tags) {
    if (tags.isEmpty) return fetchRecentTags();
    return _requestTagHistory('POST', tags: tags);
  }

  Future<List<String>> _requestTagHistory(
    String method, {
    List<String> tags = const [],
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return const [];

    final String? idToken;
    try {
      idToken = await user.getIdToken();
    } on FirebaseAuthException {
      throw const WorkRepositoryException(
        'Sesi login tidak bisa diverifikasi. Silakan masuk kembali.',
      );
    }
    if (idToken == null || idToken.isEmpty) {
      throw const WorkRepositoryException(
        'Sesi login tidak bisa diverifikasi. Silakan masuk kembali.',
      );
    }

    final uri = apiBaseUri.resolve('/api/tag-history');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $idToken',
    };
    late final http.Response response;
    try {
      if (method == 'POST') {
        response = await _client
            .post(
              uri,
              headers: {...headers, 'Content-Type': 'application/json'},
              body: jsonEncode({'tags': tags}),
            )
            .timeout(const Duration(seconds: 15));
      } else {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
      }
    } on TimeoutException {
      throw const WorkRepositoryException(
        'Server lama merespons saat memuat riwayat tag.',
      );
    } on http.ClientException {
      throw const WorkRepositoryException(
        'Server riwayat tag belum bisa dihubungi.',
      );
    } on Exception {
      throw const WorkRepositoryException(
        'Server riwayat tag belum bisa dihubungi.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const WorkRepositoryException('Respons riwayat tag tidak terbaca.');
    }

    if (response.statusCode != 200 ||
        decoded is! Map<String, dynamic> ||
        decoded['data'] is! List) {
      final errorBody = decoded is Map<String, dynamic>
          ? decoded['error']
          : null;
      final message = errorBody is Map<String, dynamic>
          ? errorBody['message']?.toString()
          : null;
      throw WorkRepositoryException(
        message ?? 'Riwayat tag gagal dimuat (${response.statusCode}).',
      );
    }

    return (decoded['data'] as List)
        .whereType<String>()
        .where((tag) => tag.isNotEmpty)
        .take(5)
        .toList(growable: false);
  }

  void dispose() => _client.close();
}
