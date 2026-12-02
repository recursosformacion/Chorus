import 'package:chorus_mobile/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prod es el entorno por defecto y apunta a Chorus', () {
    expect(parseEnvironment('prod'), AppEnvironment.prod);
    expect(parseEnvironment(''), AppEnvironment.prod);
    expect(
      resolveApiBaseUrl(environment: AppEnvironment.prod),
      'https://chorus.openmusicrepository.com',
    );
    expect(
      resolveOnboardingUrl(environment: AppEnvironment.prod),
      'https://auth.openmusicrepository.com/auth/onboarding',
    );
  });

  test('dev usa localhost y el puerto 9600/8200', () {
    expect(parseEnvironment('dev'), AppEnvironment.dev);
    expect(
      resolveApiBaseUrl(environment: AppEnvironment.dev),
      'http://127.0.0.1:9600',
    );
    expect(
      resolveOnboardingUrl(environment: AppEnvironment.dev),
      'http://127.0.0.1:8200/auth/onboarding',
    );
  });

  test('dev-emulator usa 10.0.2.2', () {
    expect(parseEnvironment('dev-emulator'), AppEnvironment.devEmulator);
    expect(
      resolveApiBaseUrl(environment: AppEnvironment.devEmulator),
      'http://10.0.2.2:9600',
    );
    expect(
      resolveOnboardingUrl(environment: AppEnvironment.devEmulator),
      'http://10.0.2.2:8200/auth/onboarding',
    );
  });

  test('los overrides mandan y se normalizan las barras finales', () {
    expect(
      resolveApiBaseUrl(
        environment: AppEnvironment.prod,
        override: 'https://staging.example.com///',
      ),
      'https://staging.example.com',
    );
    expect(
      resolveOnboardingUrl(
        environment: AppEnvironment.prod,
        override: 'https://auth.example.com/onboarding/',
      ),
      'https://auth.example.com/onboarding',
    );
  });
}
