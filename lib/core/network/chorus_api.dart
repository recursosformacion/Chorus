import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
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
  static const _baseUrl = String.fromEnvironment('CHORUS_API_BASE_URL', defaultValue: '');

  Uri _uri(String path) => Uri.parse('${_baseUrl.isEmpty ? Uri.base.origin : _baseUrl}$path');
  Future<Map<String, String>> _headers() async {
    final token = await sessionStore.readAccessToken();
    return {'Accept': 'application/json', if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token'};
  }
  Future<dynamic> get(String path) async => _decode(await _client.get(_uri(path), headers: await _headers()));
  Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final headers = await _headers();
    headers['Content-Type'] = 'application/json';
    return _decode(await _client.post(_uri(path), headers: headers, body: jsonEncode(body)));
  }
  /// Streams an authenticated binary response directly to a temporary file.
  /// This avoids holding large PDFs, audio tracks or videos in memory.
  Future<int> downloadToFile(
    String path,
    File destination, {
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    final headers = await _headers();
    headers['Accept'] = '*/*';
    final request = http.Request('GET', _uri(path))..headers.addAll(headers);
    final response = await _client.send(request);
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
    final headers = await _headers();
    headers['Accept'] = '*/*';
    final response = await _client.get(_uri(path), headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      dynamic body;
      try { body = jsonDecode(utf8.decode(response.bodyBytes)); } catch (_) {}
      final message = body is Map ? (body['detail'] ?? 'Error ${response.statusCode}').toString() : 'No se ha podido descargar el archivo (${response.statusCode}).';
      throw ChorusApiException(message, statusCode: response.statusCode);
    }
    return response;
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    try { body = response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes)); }
    catch (_) { body = response.body; }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = body is Map ? (body['detail'] ?? body['message'] ?? 'Error ${response.statusCode}').toString() : 'Error de comunicación (${response.statusCode}).';
      throw ChorusApiException(message, statusCode: response.statusCode);
    }
    return body;
  }
}
