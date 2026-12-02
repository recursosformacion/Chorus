import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/network/chorus_api.dart';
import '../../core/storage/session_store.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onLogin});
  final ChorusApi api;
  final ValueChanged<String> onLogin;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _session = const SessionStore();
  bool _busy = false;
  String? _error;
  String? _onboardingUrl;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _onboardingUrl = null;
    });
    try {
      final data = await widget.api.postPublic('/api/v1/auth/native/login', {
        'email': _email.text.trim(),
        'password': _password.text,
      });
      if (data is! Map ||
          data['access_token'] is! String ||
          data['refresh_token'] is! String) {
        throw const ChorusApiException(
          'La respuesta de acceso no contiene los tokens necesarios.',
        );
      }
      if (data['onboarding'] is Map && data['onboarding']['required'] == true) {
        final rawUrl = data['onboarding_url'] is String
            ? data['onboarding_url']
            : AppConfig.onboardingUrl;
        final uri = rawUrl is String ? Uri.tryParse(rawUrl) : null;
        // En debug (dev) osap-auth se sirve por http; en release solo https.
        final schemeOk =
            uri != null &&
            (uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http'));
        if (uri == null || !schemeOk || uri.host.isEmpty) {
          throw const ChorusApiException(
            'El servidor no ha proporcionado una URL de alta válida.',
          );
        }
        setState(() => _onboardingUrl = uri.toString());
        return;
      }
      await _session.saveAccessToken(data['access_token'] as String);
      await _session.saveRefreshToken(data['refresh_token'] as String);
      final profile = await widget.api.get('/api/v1/auth/me');
      final user = profile is Map && profile['user'] is Map
          ? profile['user'] as Map
          : profile is Map
          ? profile
          : <String, dynamic>{};
      final userKey =
          (user['id'] ??
                  user['user_id'] ??
                  user['sub'] ??
                  _email.text.trim().toLowerCase())
              .toString();
      await _session.saveUserKey(userKey);
      if (mounted) widget.onLogin(userKey);
    } on ChorusApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'No se ha podido conectar con Chorus.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openOnboarding() async {
    final url = _onboardingUrl;
    if (url == null) return;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted)
      setState(
        () => _error = 'No se ha podido abrir el navegador. Entra en $url',
      );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.music_note_rounded,
                    size: 56,
                    color: Color(0xFF24594D),
                  ),
                  const SizedBox(height: 18),
                  const Text('CHORUS · MÓVIL'),
                  const SizedBox(height: 8),
                  Text(
                    'Tu espacio musical,\nsiempre contigo',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text('Accede con tu cuenta de Chorus.'),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || !v.contains('@')
                        ? 'Introduce un correo válido'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(
                      labelText: 'Contraseña',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.isEmpty
                        ? 'Introduce tu contraseña'
                        : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  if (_onboardingUrl != null) ...[
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Tu cuenta está creada. Antes de entrar, completa tu ficha y la entidad a la que perteneces.',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _onboardingUrl!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: _openOnboarding,
                              icon: const Icon(Icons.open_in_new),
                              label: const Text('Completar mi alta'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('Entrar'),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
