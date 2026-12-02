# Chorus Mobile

Cliente móvil independiente de Chorus, desarrollado con Flutter para Android e iOS.

## Responsabilidades

- Este repositorio contiene exclusivamente la experiencia móvil.
- La aplicación host y su backend siguen siendo responsabilidad de `recursosformacion/ai_chorus`.
- El host se consulta como referencia de lectura para mantener compatibilidad con sus contratos y evolución.
- No se duplican modelos, permisos ni reglas de negocio del servidor.

## Alcance funcional previsto

1. **Trabajar con partituras**: acceso al catálogo musical OSAP y a los recursos disponibles.
2. **Preparar conciertos**: seleccionar primero un espacio y, después, uno de sus trabajos de preparación; acceder a sus canciones y materiales.
3. **Visor común**: partituras PDF, audio y vídeo.
4. **Offline-first**: descarga explícita de trabajos y materiales para ensayos y actuaciones sin conectividad.

## Tecnología

- Flutter 3.50.1 estable / Dart 3.14 (mínimo compatible: Flutter 3.47 / Dart 3.13).
- Material 3 adaptable a móvil y tablet, en vertical y horizontal.
- SQLite para metadatos, caché y posición de lectura.
- Almacenamiento privado local para archivos y almacenamiento seguro del sistema para la sesión.
- El servidor Chorus sigue siendo la fuente de verdad.

## Estado

Se ha creado la base Flutter: acceso, cliente HTTP, persistencia SQLite, flujo espacio → trabajo → canción, visor multimedia inicial y estructura de almacenamiento local. El prototipo PWA anterior se conserva en la raíz como referencia; no es el runtime definitivo.

**Integraciones todavía pendientes:**
- La pantalla «Trabajar con partituras» necesita confirmar las rutas del catálogo OSAP.
- El host aún debe confirmar el endpoint de descarga binaria; por eso la transferencia de archivos no está activada.
- El DTO de archivos necesita incluir `resource_id` para relacionar cada fichero con su canción sin atribuciones incorrectas.
- La sesión nativa necesita un contrato de renovación de token; mientras tanto, la app requiere volver a iniciar sesión cuando caduque.
- Falta validación en dispositivos Android e iOS reales.

La caché y las descargas se aíslan por cuenta. Cerrar sesión elimina los archivos offline de esa cuenta para proteger la privacidad del dispositivo.

Consulta [docs/FLUTTER_ARCHITECTURE.md](docs/FLUTTER_ARCHITECTURE.md) y [docs/INTEGRATION.md](docs/INTEGRATION.md).

## Preparar el entorno nativo

Con Flutter SDK instalado, ejecutar una vez desde la raíz:

```sh
flutter create --platforms=android,ios .
flutter pub get
flutter analyze
flutter test
```

Las URLs están centralizadas en `lib/core/config/app_config.dart`. No se debe
asumir que el origen del navegador existe en una app nativa.

| Entorno | `APP_ENV` | API Chorus | Alta |
|---|---|---|---|
| Producción (defecto) | `prod` | `https://chorus.openmusicrepository.com` | `https://auth.openmusicrepository.com/auth/onboarding` |
| Desarrollo USB | `dev` | `http://127.0.0.1:9600` | `http://127.0.0.1:8200/auth/onboarding` |
| Emulador Android | `dev-emulator` | `http://10.0.2.2:9600` | `http://10.0.2.2:8200/auth/onboarding` |

```sh
# Producción (no hace falta define)
flutter build apk

# Desarrollo en móvil físico por USB
./scripts/run-android-dev.ps1

# Emulador Android
flutter run --dart-define=APP_ENV=dev-emulator
```

El script de desarrollo ejecuta `adb reverse` para los puertos **9600** (API) y
**8200** (auth/alta). Si usas un host o puerto distinto, se puede sobrescribir
sin tocar código:

```sh
flutter run --dart-define=APP_ENV=dev \
  --dart-define=CHORUS_API_BASE_URL=http://127.0.0.1:9700 \
  --dart-define=CHORUS_ONBOARDING_URL=http://127.0.0.1:8200/auth/onboarding
```

En Android, solo el manifiesto de **debug** permite HTTP en claro; el build de
producción exige HTTPS. Si se genera la plataforma iOS, habrá que añadir
`NSAllowsLocalNetworking` para el desarrollo local.
