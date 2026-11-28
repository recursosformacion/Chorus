import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  const SessionStore();
  static const _tokenKey = 'chorus.access_token';
  static const _refreshKey = 'chorus.refresh_token';
  static const _userKey = 'chorus.user_key';
  static const _storage = FlutterSecureStorage();
  Future<void> saveAccessToken(String token) => _storage.write(key: _tokenKey, value: token);
  Future<String?> readAccessToken() => _storage.read(key: _tokenKey);
  Future<void> saveRefreshToken(String token) => _storage.write(key: _refreshKey, value: token);
  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);
  Future<void> saveUserKey(String userKey) => _storage.write(key: _userKey, value: userKey);
  Future<String?> readUserKey() => _storage.read(key: _userKey);
  Future<void> clear() async { await _storage.delete(key: _tokenKey); await _storage.delete(key: _refreshKey); await _storage.delete(key: _userKey); }
}
