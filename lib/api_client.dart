import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

class DialerApiClient {
  final String baseUrl;
  String? accessToken;
  String? refreshToken;

  DialerApiClient({required String serverUrl, this.accessToken, this.refreshToken})
      : baseUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final encoded = body != null ? jsonEncode(body) : null;

    http.Response res;
    if (method == 'GET') {
      res = await http.get(uri, headers: _headers());
    } else if (method == 'POST') {
      res = await http.post(uri, headers: _headers(), body: encoded);
    } else if (method == 'PATCH') {
      res = await http.patch(uri, headers: _headers(), body: encoded);
    } else {
      throw UnsupportedError('Unsupported HTTP method: $method');
    }

    final decoded = res.body.isNotEmpty
        ? jsonDecode(res.body) as Map<String, dynamic>
        : <String, dynamic>{};

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = decoded['message'];
      throw ApiException(
        msg is List ? msg.join(', ') : (msg?.toString() ?? 'Request failed (${res.statusCode})'),
        res.statusCode,
      );
    }
    return decoded;
  }

  Future<Map<String, dynamic>> claimPairing({
    required String code,
    String deviceLabel = 'Flutter Mobile App',
  }) async {
    final data = await _request('POST', '/pairing/claim', body: {
      'code': code.trim().replaceAll(RegExp(r'\s+'), ''),
      'deviceLabel': deviceLabel,
    });
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    String? companySlug,
    String deviceLabel = 'Flutter Mobile',
  }) async {
    final data = await _request('POST', '/auth/login', body: {
      'email': email.trim(),
      'password': password,
      'deviceType': 'mobile',
      'deviceLabel': deviceLabel,
      if (companySlug != null && companySlug.trim().isNotEmpty)
        'companySlug': companySlug.trim(),
    });
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> me() => _request('GET', '/auth/me');

  Future<Map<String, dynamic>> listCampaigns() => _request('GET', '/campaigns');

  Future<Map<String, dynamic>> getCampaign(String id) => _request('GET', '/campaigns/$id');

  Future<Map<String, dynamic>> stopCampaign(String id) =>
      _request('POST', '/campaigns/$id/stop');

  Future<Map<String, dynamic>> setDisposition({
    required String campaignId,
    required String contactId,
    required String disposition,
    String? notes,
    bool addToOptOut = false,
  }) =>
      _request('POST', '/campaigns/$campaignId/contacts/$contactId/disposition', body: {
        'disposition': disposition,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'addToOptOut': addToOptOut,
      });

  Future<Map<String, dynamic>> uploadRecordingFile({
    required String campaignId,
    required String attemptId,
    required String filename,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final uri = Uri.parse('$baseUrl/campaigns/$campaignId/attempts/$attemptId/recording-upload');
    final cleanMime = mimeType.split(';').first.trim();
    final safeMime = cleanMime.isNotEmpty ? cleanMime : 'application/octet-stream';
    final res = await http
        .post(
          uri,
          headers: {
            'Content-Type': safeMime,
            'X-Recording-Filename': Uri.encodeComponent(filename),
            if (accessToken != null && accessToken!.isNotEmpty)
              'Authorization': 'Bearer $accessToken',
          },
          body: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        )
        .timeout(const Duration(seconds: 60));

    Map<String, dynamic> decoded = <String, dynamic>{};
    if (res.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(res.body);
        if (parsed is Map<String, dynamic>) decoded = parsed;
      } catch (_) {
        // Non-JSON response (e.g. proxy HTML error page).
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = decoded['message'];
      final text = msg is List
          ? msg.join(', ')
          : (msg?.toString().trim().isNotEmpty == true
              ? msg.toString()
              : 'HTTP ${res.statusCode}');
      throw ApiException(text, res.statusCode);
    }
    return decoded;
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } catch (_) {
      // Ignore logout errors while disconnecting locally.
    }
  }
}
