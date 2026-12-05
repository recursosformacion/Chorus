import 'dart:convert';

import 'package:chorus_mobile/core/auth/biometric_auth_service.dart';
import 'package:chorus_mobile/core/network/chorus_api.dart';
import 'package:chorus_mobile/core/storage/session_store.dart';
import 'package:chorus_mobile/features/auth/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSessionStore extends SessionStore {
  _FakeSessionStore({this.savedEmail, this.savedPassword});

  String? accessToken;
  String? refreshToken;
  String? userKey;
  String? savedEmail;
  String? savedPassword;

  @override
  Future<void> saveAccessToken(String token) async => accessToken = token;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<void> saveRefreshToken(String token) async => refreshToken = token;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveUserKey(String key) async => userKey = key;

  @override
  Future<String?> readUserKey() async => userKey;

  @override
  Future<void> saveCredentials({
    required String email,
    required String password,
  }) async {
    savedEmail = email;
    savedPassword = password;
  }

  @override
  Future<({String email, String password})?> readSavedCredentials() async {
    if (savedEmail == null || savedPassword == null) return null;
    return (email: savedEmail!, password: savedPassword!);
  }

  @override
  Future<void> clearSavedCredentials() async {
    savedEmail = null;
    savedPassword = null;
  }
}

class _FakeBiometricAuth extends BiometricAuthService {
  _FakeBiometricAuth({this.available = true, this.authResult = true});

  final bool available;
  final bool authResult;
  int authenticateCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate({
    String reason = 'Confirma tu identidad para entrar en Chorus',
  }) async {
    authenticateCalls += 1;
    return authResult;
  }
}

ChorusApi _fakeApi(_FakeSessionStore store) {
  final client = MockClient((request) async {
    if (request.url.path.endsWith('/api/v1/auth/native/login')) {
      return http.Response(
        jsonEncode({'access_token': 'acc-1', 'refresh_token': 'ref-1'}),
        200,
      );
    }
    if (request.url.path.endsWith('/api/v1/auth/me')) {
      return http.Response(jsonEncode({'id': 'user-42'}), 200);
    }
    return http.Response('not found', 404);
  });
  return ChorusApi(sessionStore: store, client: client);
}

void main() {
  testWidgets('permite mostrar y ocultar la contraseña', (tester) async {
    final store = _FakeSessionStore();
    final bio = _FakeBiometricAuth(available: false);

    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          api: _fakeApi(store),
          sessionStore: store,
          biometricAuth: bio,
          onLogin: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final passwordEditable = find.byType(EditableText).at(1);
    expect(tester.widget<EditableText>(passwordEditable).obscureText, isTrue);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();
    expect(tester.widget<EditableText>(passwordEditable).obscureText, isFalse);

    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pump();
    expect(tester.widget<EditableText>(passwordEditable).obscureText, isTrue);
  });

  testWidgets('memoriza credenciales y permite acceso biométrico', (
    tester,
  ) async {
    final store = _FakeSessionStore(
      savedEmail: 'coro@ejemplo.com',
      savedPassword: 'secreto123',
    );
    final bio = _FakeBiometricAuth(available: true, authResult: true);
    String? loggedUser;

    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          api: _fakeApi(store),
          sessionStore: store,
          biometricAuth: bio,
          onLogin: (u) => loggedUser = u,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bioButton = find.text('Entrar con biometría');
    expect(bioButton, findsOneWidget);

    await tester.ensureVisible(bioButton);
    await tester.pumpAndSettle();
    await tester.tap(bioButton);
    await tester.pumpAndSettle();

    expect(bio.authenticateCalls, 1);
    expect(loggedUser, 'user-42');
    expect(store.savedEmail, 'coro@ejemplo.com');
    expect(store.savedPassword, 'secreto123');
  });
}
