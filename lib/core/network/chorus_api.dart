import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../storage/session_store.dart';

class ChorusApiException implements Exception {
  const ChorusApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class ChorusApi {
  ChorusApi({required this.sessionStore, http.Client? client})
    : _client = client ?? http.Client();
  final SessionStore sessionStore;
  final http.Client _client;

  /// URLs de dev/prod centralizadas en `AppConfig`.
  /// Dev USB: `--dart-define=APP_ENV=dev` + `adb reverse tcp:9600 tcp:9600`.
  Future<String?>? _refreshing;

  Uri _uri(String path) {
    final base = AppConfig.apiBaseUrl;
    if (base.isEmpty) {
      throw const ChorusApiException(
        'Servidor Chorus no configurado (APP_ENV o CHORUS_API_BASE_URL).',
      );
    }
    return Uri.parse('${base.replaceAll(RegExp(r'/+$'), '')}$path');
  }

  Future<Map<String, String>> _headers({bool authenticated = true}) async {
    if (!authenticated) return {'Accept': 'application/json'};
    final token = await sessionStore.readAccessToken();
    return {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) async {
    Future<http.Response> request() async {
      final headers = await _headers(authenticated: authenticated);
      if (body != null) headers['Content-Type'] = 'application/json';
      final uri = _uri(path);
      final payload = body == null ? null : jsonEncode(body);
      switch (method) {
        case 'POST':
          return _client.post(uri, headers: headers, body: payload);
        case 'PUT':
          return _client.put(uri, headers: headers, body: payload);
        case 'PATCH':
          return _client.patch(uri, headers: headers, body: payload);
        default:
          return _client.get(uri, headers: headers);
      }
    }

    var response = await request();
    if (authenticated && response.statusCode == 401) {
      final refreshed = await _refreshAccessToken();
      if (refreshed != null) response = await request();
    }
    return response;
  }

  Future<String?> _refreshAccessToken() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    _refreshing = _doRefresh();
    return _refreshing!.whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh() async {
    final refreshToken = await sessionStore.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;
    try {
      final response = await _client.post(
        _uri('/api/v1/auth/refresh/native'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'refresh_token': refreshToken}),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map || data['access_token'] is! String) return null;
      await sessionStore.saveAccessToken(data['access_token'] as String);
      if (data['refresh_token'] is String) {
        await sessionStore.saveRefreshToken(data['refresh_token'] as String);
      }
      return data['access_token'] as String;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> get(String path) async => _decode(await _send('GET', path));

  Future<dynamic> post(String path, Map<String, dynamic> body) async =>
      _decode(await _send('POST', path, body: body));

  /// Login/refresh nativos: no envía el access token anterior.
  Future<dynamic> postPublic(String path, Map<String, dynamic> body) async =>
      _decode(await _send('POST', path, body: body, authenticated: false));

  /// Streams an authenticated binary response directly to a temporary file.
  /// This avoids holding large PDFs, audio tracks or videos in memory.
  Future<int> downloadToFile(
    String path,
    File destination, {
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    Future<http.StreamedResponse> open() async {
      final headers = await _headers();
      headers['Accept'] = '*/*';
      final request = http.Request('GET', _uri(path))..headers.addAll(headers);
      return _client.send(request);
    }

    var response = await open();
    if (response.statusCode == 401) {
      final refreshed = await _refreshAccessToken();
      if (refreshed != null) response = await open();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final bytes = await response.stream.toBytes();
      dynamic body;
      try {
        body = jsonDecode(utf8.decode(bytes));
      } catch (_) {}
      final message = body is Map
          ? (body['detail'] ?? 'Error ${response.statusCode}').toString()
          : 'No se ha podido descargar el archivo (${response.statusCode}).';
      throw ChorusApiException(message, statusCode: response.statusCode);
    }

    final totalBytes = int.tryParse(response.headers['content-length'] ?? '');
    var receivedBytes = 0;
    final sink = destination.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(receivedBytes, totalBytes);
      }
      await sink.flush();
      await sink.close();
      return receivedBytes;
    } catch (_) {
      await sink.close();
      rethrow;
    }
  }

  Future<http.Response> getBytes(String path) async {
    final response = await _send('GET', path);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      dynamic body;
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {}
      final message = body is Map
          ? (body['detail'] ?? 'Error ${response.statusCode}').toString()
          : 'No se ha podido descargar el archivo (${response.statusCode}).';
      throw ChorusApiException(message, statusCode: response.statusCode);
    }
    return response;
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    try {
      body = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      body = response.body;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = body is Map
          ? (body['detail'] ??
                    body['message'] ??
                    'Error ${response.statusCode}')
                .toString()
          : 'Error de comunicación (${response.statusCode}).';
      throw ChorusApiException(message, statusCode: response.statusCode);
    }
    return body;
  }
}
