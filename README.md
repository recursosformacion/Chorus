# Chorus Mobile

Cliente móvil independiente de Chorus, desarrollado con Flutter para Android e iOS.

## Responsabilidades

- Este repositorio contiene exclusivamente la experiencia móvil.
- La aplicación host y su backend siguen siendo responsabilidad de `recursosformacion/ai_chorus`.
- El host se consulta como referencia de lectura para mantener compatibilidad con sus contratos y evolución.
- No se duplican modelos, permisos ni reglas de negocio del servidor.

## Alcance funcional

1. **Trabajar con partituras**: acceso al catálogo musical OSAP y a los recursos disponibles.
2. **Preparar conciertos**: seleccionar primero un espacio y, después, uno de sus trabajos de preparación; acceder a sus canciones y materiales.
3. **Visor común**: partituras PDF, audio y vídeo.
4. **Offline-first**: descarga explícita de trabajos y materiales para ensayos y actuaciones sin conectividad.

## Tecnología

- Flutter 3.50.1 estable / Dart 3.14 (mínimo compatible: Flutter 3.47 / Dart 3.13).
- Flutter / Dart, interfaz Material 3 adaptable a móvil y tablet, vertical y horizontal.
- SQLite para metadatos, caché y posición de lectura.
- Archivos en el almacenamiento privado de la aplicación.
- Almacenamiento seguro del sistema para la sesión.
- El servidor Chorus sigue siendo la fuente de verdad.

## Estado

Se ha creado la base Flutter: acceso, cliente HTTP, persistencia SQLite, flujo espacio → trabajo → canción, visor multimedia inicial y almacenamiento local de archivos. El prototipo PWA anterior se conserva en la raíz como referencia; no es el runtime definitivo.

La integración completa del catálogo OSAP y la validación en dispositivos Android/iOS siguen pendientes. Consulta [docs/FLUTTER_ARCHITECTURE.md](docs/FLUTTER_ARCHITECTURE.md) y [docs/INTEGRATION.md](docs/INTEGRATION.md).

## Preparar el entorno nativo

Con Flutter SDK instalado, ejecutar una vez desde la raíz:

```sh
flutter create --platforms=android,ios .
flutter pub get
flutter analyze
```

Para ejecutar indicando el host:

```sh
flutter run --dart-define=CHORUS_API_BASE_URL=https://URL-DEL-HOST
```

La URL de API debe configurarse explícitamente en Android/iOS; no se debe asumir que el origen del navegador existe en una app nativa.
