import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  const SessionStore();
  static const _tokenKey = 'chorus.access_token';
  static const _refreshKey = 'chorus.refresh_token';
  static const _userKey = 'chorus.user_key';
  static const _savedEmailKey = 'chorus.saved_email';
  static const _savedPasswordKey = 'chorus.saved_password';
  static const _storage = FlutterSecureStorage();

  Future<void> saveAccessToken(String token) =>
      _storage.write(key: _tokenKey, value: token);
  Future<String?> readAccessToken() => _storage.read(key: _tokenKey);
  Future<void> saveRefreshToken(String token) =>
      _storage.write(key: _refreshKey, value: token);
  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);
  Future<void> saveUserKey(String userKey) =>
      _storage.write(key: _userKey, value: userKey);
  Future<String?> readUserKey() => _storage.read(key: _userKey);

  Future<void> saveCredentials({
    required String email,
    required String password,
  }) async {
    await _storage.write(key: _savedEmailKey, value: email);
    await _storage.write(key: _savedPasswordKey, value: password);
  }

  Future<({String email, String password})?> readSavedCredentials() async {
    final email = await _storage.read(key: _savedEmailKey);
    final password = await _storage.read(key: _savedPasswordKey);
    if (email == null ||
        email.isEmpty ||
        password == null ||
        password.isEmpty) {
      return null;
    }
    return (email: email, password: password);
  }

  Future<void> clearSavedCredentials() async {
    await _storage.delete(key: _savedEmailKey);
    await _storage.delete(key: _savedPasswordKey);
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _userKey);
  }
}
