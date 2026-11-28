# Chorus Mobile

Aplicación móvil independiente para Chorus, desarrollada en este repositorio.

## Responsabilidades

- Este repositorio contiene exclusivamente la experiencia móvil.
- La aplicación host y su backend siguen siendo responsabilidad de `recursosformacion/ai_chorus`.
- `ai_chorus` se consulta como referencia de lectura para mantener compatibilidad con sus contratos y evolución.
- No se duplican modelos, permisos ni reglas de negocio del servidor.

## Alcance funcional

1. **Trabajar con partituras**: acceso al catálogo musical y a los recursos disponibles.
2. **Preparar conciertos**: seleccionar primero un espacio y, después, uno de sus trabajos de preparación; acceder a sus canciones y materiales.
3. **Visor común**: partituras PDF, audio y vídeo, con cambio rápido entre archivos.
4. **Offline-first**: descarga explícita de trabajos y materiales para ensayos y actuaciones sin conectividad.

## Principios técnicos

- PWA instalable, interfaz responsive para móvil y tablet, vertical y horizontal.
- Frontend independiente y sin dependencias de build en la primera etapa.
- IndexedDB para metadatos y estado de lectura; almacenamiento local de blobs para materiales descargados.
- El servidor Chorus sigue siendo la fuente de verdad.
- En la primera versión, las operaciones que modifican datos compartidos requieren conexión.
- No se guardan contraseñas ni tokens de larga duración en IndexedDB.
- No se modifica el backend ni la base de datos de Chorus desde este repositorio.

## Estado

Base inicial de la aplicación móvil. La integración con autenticación y contratos API se completa contra las rutas verificadas en `docs/INTEGRATION.md`.
