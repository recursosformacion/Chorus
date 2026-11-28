# Integración móvil con Chorus host

Documento basado en la lectura del repositorio `recursosformacion/ai_chorus`. El host es la autoridad para identidad, permisos, espacios, trabajos y materiales. La app móvil no replica esas reglas.

## Endpoints identificados

| Uso móvil | Método y ruta |
|---|---|
| Login | `POST /api/v1/auth/login` |
| Perfil / validar sesión | `GET /api/v1/auth/me` |
| Logout | `POST /api/v1/auth/logout` |
| Refresh web | `POST /api/v1/auth/refresh` |
| Listar espacios | `GET /api/v1/spaces` |
| Trabajos de un espacio | `GET /api/v1/spaces/{space_id}/preparation-works` |
| Canciones/items | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/items` |
| Archivos del trabajo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files` |

Las rutas deben volver a comprobarse contra el host antes de una publicación móvil. La tabla refleja las rutas identificadas en el código consultado, no una garantía de que estén habilitadas en producción para clientes nativos.

## Identidad y sesión móvil

El login host devuelve `access_token`; las llamadas protegidas usan `Authorization: Bearer <access_token>`. La PWA anterior utiliza `POST /api/v1/auth/refresh` con cookie HttpOnly `chorus_refresh`. No se ha identificado un contrato de refresh nativo basado en token.

La implementación Flutter almacena el access token en el almacenamiento seguro del sistema. Hasta que el host documente un mecanismo de renovación para clientes nativos, si el token caduca habrá que iniciar sesión de nuevo. No se guarda la contraseña ni se simula un refresh inexistente. No se modifica el backend desde este repositorio.

Pendiente de acordar con el host:
- mecanismo de refresh/revocación para Android e iOS;
- política de expiración del access token;
- logout e invalidación de sesión en todos los dispositivos;
- futuro login OIDC/social mediante App Links / Universal Links si se requiere.

## Contratos de datos pendientes

1. **Spaces**: confirmar DTO exacto (el cliente usa provisionalmente `id`, `name`, `space_type`).
2. **Preparation works**: confirmar DTO y campos de presentación.
3. **Items**: confirmar identidad del item, `work_id`, `resource_id` y título estable.
4. **Files**: el DTO identificado contiene `id`, `file_id`, `purpose`, `name`, `original_name`, `display_name`, `mime_type`, `size_bytes`, `sha256` y `part_label`. No contiene `resource_id`.
5. **Descarga**: no se ha confirmado todavía el endpoint de descarga binaria. El host debe documentar la ruta real, si usa `file_id` o el identificador de referencia `id`, autenticación, soporte Range/resume, límites de tamaño y checksum.

### Bloqueo canción → archivo

Los items identifican un Resource concreto, pero el DTO de archivos no devuelve la relación con ese Resource. La app no debe presentar todos los archivos del trabajo como si pertenecieran a cada canción.

**Cambio contractual solicitado al host:** incluir `resource_id` (y preferiblemente `work_id`) en cada DTO de archivo. Mientras no exista, la app puede descargar el conjunto completo de archivos del trabajo, pero no atribuirlos individualmente a una canción.

## Offline-first

- SQLite conserva espacios, trabajos, items, metadatos de archivos y posiciones de lectura.
- Los binarios se guardan en el directorio privado de la app y se indexan en SQLite.
- El gestor local y su índice SQLite están preparados para descargas explícitas por trabajo, pero la transferencia binaria queda bloqueada hasta confirmar el endpoint real del host. Eliminar una copia local nunca eliminará el material del servidor.
- En la primera versión, las operaciones de gestión que modifican datos compartidos requieren conexión.
- Los permisos revocados solo se pueden conocer al reconectar. El contenido offline se autorizó en el momento de la descarga.
- En iOS no se presupone descarga fiable en segundo plano; la descarga inicial se realiza en primer plano.

## Catálogo OSAP

El modo **Trabajar con partituras** necesita identificar las rutas host para búsqueda de Work, selección de Resource y obtención de Files. No se conectará directamente a tablas ni se duplicará el catálogo OSAP. Hasta confirmar esas rutas, la pantalla se mantiene pendiente.

## Prototipo anterior

Los archivos `index.html`, `mobile.js`, `mobile.css`, `manifest.webmanifest` y `sw.js` corresponden al prototipo PWA inicial. Se conservan como referencia de flujo y diseño, pero la aplicación objetivo es Flutter.
