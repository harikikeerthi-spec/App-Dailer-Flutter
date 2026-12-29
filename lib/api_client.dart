import 'dart:convert';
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

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } catch (_) {
      // Ignore logout errors while disconnecting locally.
    }
  }

  Future<Map<String, dynamic>> aiStatus() => _request('GET', '/ai/status');

  Future<Map<String, dynamic>> aiChat({
    required String message,
    List<Map<String, String>> history = const [],
  }) =>
      _request('POST', '/ai/chat', body: {
        'message': message,
        'history': history,
      });

  Future<Map<String, dynamic>> aiCallScript({
    String? contactName,
    String? callCategory,
    String? goal,
    String language = 'English',
  }) =>
      _request('POST', '/ai/call-script', body: {
        if (contactName != null && contactName.isNotEmpty) 'contactName': contactName,
        if (callCategory != null && callCategory.isNotEmpty) 'callCategory': callCategory,
        if (goal != null && goal.isNotEmpty) 'goal': goal,
        'language': language,
      });

  Future<Map<String, dynamic>> aiSummarizeNote({
    String? contactName,
    String? outcome,
    required String notes,
    String? callCategory,
  }) =>
      _request('POST', '/ai/summarize-note', body: {
        if (contactName != null && contactName.isNotEmpty) 'contactName': contactName,
        if (outcome != null && outcome.isNotEmpty) 'outcome': outcome,
        'notes': notes,
        if (callCategory != null && callCategory.isNotEmpty) 'callCategory': callCategory,
      });

  Future<Map<String, dynamic>> aiHistoryInsights() => _request('GET', '/ai/history-insights');
}
