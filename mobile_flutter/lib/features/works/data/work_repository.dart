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

  Future<bool> isCurrentUserAdmin() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return false;

    final headers = await _authenticatedHeaders();
    final response = await _send(
      () => _client.get(apiBaseUri.resolve('/api/me'), headers: headers),
      'Status akun belum bisa dimuat.',
    );
    final decoded = _decodeJson(
      response.body,
      'Respons status akun tidak terbaca.',
    );
    if (response.statusCode != 200 || decoded['data'] is! Map) {
      throw WorkRepositoryException(
        _errorMessage(
          decoded,
          'Status akun gagal dimuat (${response.statusCode}).',
        ),
      );
    }
    return (decoded['data'] as Map)['role'] == 'admin';
  }

  Future<String> createAdminLoginTicket() async {
    final headers = await _authenticatedHeaders(json: true);
    final response = await _send(
      () => _client.post(
        apiBaseUri.resolve('/api/admin/login-ticket'),
        headers: headers,
        body: jsonEncode(const {}),
      ),
      'Website Admin belum bisa dibuka. Periksa apakah API sedang berjalan.',
    );
    final decoded = _decodeJson(
      response.body,
      'Respons login Website Admin tidak terbaca.',
    );
    final data = decoded['data'];
    final ticket = data is Map ? data['ticket']?.toString() : null;
    if (response.statusCode != 200 || ticket == null || ticket.isEmpty) {
      throw WorkRepositoryException(
        _errorMessage(decoded, 'Website Admin belum bisa dibuka.'),
      );
    }
    return ticket;
  }

  Future<void> deleteWork({required String id, required String reason}) async {
    final normalizedId = id.trim();
    final normalizedReason = reason.trim();
    if (normalizedId.isEmpty || normalizedReason.isEmpty) {
      throw const WorkRepositoryException(
        'Karya dan alasan penghapusan wajib diisi.',
      );
    }

    final headers = await _authenticatedHeaders(json: true);
    final uri = apiBaseUri.resolve(
      '/api/works/${Uri.encodeComponent(normalizedId)}',
    );
    final response = await _send(
      () => _client.delete(
        uri,
        headers: headers,
        body: jsonEncode({'reason': normalizedReason}),
      ),
      'Server gagal memproses penghapusan karya.',
    );
    final decoded = _decodeJson(
      response.body,
      'Respons penghapusan tidak terbaca.',
    );
    if (response.statusCode != 200) {
      throw WorkRepositoryException(
        _errorMessage(decoded, 'Karya gagal dihapus (${response.statusCode}).'),
      );
    }
  }

  Future<List<Map<String, dynamic>>> fetchNotifications() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return const [];

    final headers = await _authenticatedHeaders();
    final response = await _send(
      () => _client.get(
        apiBaseUri.resolve('/api/notifications'),
        headers: headers,
      ),
      'Notifikasi belum bisa dimuat.',
    );
    final decoded = _decodeJson(
      response.body,
      'Respons notifikasi tidak terbaca.',
    );
    if (response.statusCode != 200 || decoded['data'] is! List) {
      throw WorkRepositoryException(
        _errorMessage(
          decoded,
          'Notifikasi gagal dimuat (${response.statusCode}).',
        ),
      );
    }
    return (decoded['data'] as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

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

  Future<Map<String, String>> _authenticatedHeaders({bool json = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw const WorkRepositoryException('Masuk ke akun terlebih dahulu.');
    }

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

    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $idToken',
      if (json) 'Content-Type': 'application/json',
    };
  }

  Future<http.Response> _send(
    Future<http.Response> Function() request,
    String fallbackMessage,
  ) async {
    try {
      return await request().timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw WorkRepositoryException(fallbackMessage);
    } on http.ClientException {
      throw WorkRepositoryException(fallbackMessage);
    } on WorkRepositoryException {
      rethrow;
    } on Exception {
      throw WorkRepositoryException(fallbackMessage);
    }
  }

  Map<String, dynamic> _decodeJson(String body, String errorMessage) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // The caller receives one stable user-facing message for malformed API data.
    }
    throw WorkRepositoryException(errorMessage);
  }

  String _errorMessage(Map<String, dynamic> decoded, String fallback) {
    final error = decoded['error'];
    if (error is Map && error['message'] is String) {
      return error['message'] as String;
    }
    return fallback;
  }

  void dispose() => _client.close();
}
