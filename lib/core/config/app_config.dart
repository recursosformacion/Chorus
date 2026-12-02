/// Configuración de entornos de Chorus móvil.
///
/// Selección:
///   flutter run --dart-define=APP_ENV=dev
///   flutter run --dart-define=APP_ENV=dev-emulator
///   flutter build apk --dart-define=APP_ENV=prod   (prod es el valor por defecto)
///
/// Se puede forzar una URL concreta sin tocar código:
///   --dart-define=CHORUS_API_BASE_URL=https://mi-host
///   --dart-define=CHORUS_ONBOARDING_URL=https://mi-auth/auth/onboarding
enum AppEnvironment { prod, dev, devEmulator }

class AppConfig {
  const AppConfig._();

  static const _env = String.fromEnvironment('APP_ENV', defaultValue: 'prod');
  static const _apiOverride = String.fromEnvironment('CHORUS_API_BASE_URL');
  static const _onboardingOverride = String.fromEnvironment(
    'CHORUS_ONBOARDING_URL',
  );

  static AppEnvironment get environment => parseEnvironment(_env);
  static bool get isProduction => environment == AppEnvironment.prod;

  static String get apiBaseUrl =>
      resolveApiBaseUrl(environment: environment, override: _apiOverride);

  static String get onboardingUrl => resolveOnboardingUrl(
    environment: environment,
    override: _onboardingOverride,
  );
}

/// Valores admitidos: `prod` (por defecto), `dev` y `dev-emulator`.
AppEnvironment parseEnvironment(String value) {
  switch (value.trim().toLowerCase()) {
    case 'dev':
    case 'development':
      return AppEnvironment.dev;
    case 'dev-emulator':
    case 'emulator':
      return AppEnvironment.devEmulator;
    case 'prod':
    case 'production':
    default:
      return AppEnvironment.prod;
  }
}

/// Host de la API Chorus. El host público de producción es Chorus, no Auth.
String resolveApiBaseUrl({
  required AppEnvironment environment,
  String override = '',
}) {
  final explicit = _normalizeBase(override);
  if (explicit.isNotEmpty) return explicit;
  switch (environment) {
    case AppEnvironment.dev:
      // Android físico por USB: adb reverse tcp:9600 tcp:9600
      return 'http://127.0.0.1:9600';
    case AppEnvironment.devEmulator:
      // Emulador Android: 10.0.2.2 apunta al host del PC.
      return 'http://10.0.2.2:9600';
    case AppEnvironment.prod:
      return 'https://chorus.openmusicrepository.com';
  }
}

/// URL de la pantalla de alta. Normalmente la devuelve el host en el login;
/// esta es la alternativa si el host no la incluye.
String resolveOnboardingUrl({
  required AppEnvironment environment,
  String override = '',
}) {
  final explicit = _normalizeBase(override);
  if (explicit.isNotEmpty) return explicit;
  switch (environment) {
    case AppEnvironment.dev:
      return 'http://127.0.0.1:8200/auth/onboarding';
    case AppEnvironment.devEmulator:
      return 'http://10.0.2.2:8200/auth/onboarding';
    case AppEnvironment.prod:
      return 'https://auth.openmusicrepository.com/auth/onboarding';
  }
}

String _normalizeBase(String value) =>
    value.trim().replaceAll(RegExp(r'/+$'), '');
