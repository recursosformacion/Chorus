import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  const SessionStore();
  static const _key = 'chorus.access_token';
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
  Future<void> saveAccessToken(String token) => _storage.write(key: _key, value: token);
  Future<String?> readAccessToken() => _storage.read(key: _key);
  Future<void> clear() => _storage.delete(key: _key);
}
