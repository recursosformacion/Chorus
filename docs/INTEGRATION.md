# Integración móvil con Chorus host

Documento de trabajo basado en lectura del repositorio `recursosformacion/ai_chorus` (rama `main`). El host es la autoridad para identidad, permisos, espacios, trabajos y materiales. La app móvil no replica esas reglas.

## Endpoints verificados en el código host

| Uso móvil | Método y ruta | Estado |
|---|---|---|
| Perfil / comprobar sesión | `GET /api/v1/auth/me` | Ruta identificada; requiere Bearer access token |
| Listar espacios visibles | `GET /api/v1/spaces` | Ruta identificada |
| Trabajos de un espacio | `GET /api/v1/spaces/{space_id}/preparation-works` | Ruta identificada |
| Canciones/items de un trabajo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/items` | Ruta identificada |
| Archivos asociados a un trabajo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files` | Ruta identificada |
| Descargar un archivo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files/{file_id}/download` | Ruta identificada |

## Identidad y sesión: punto que debe cerrarse antes de integrar

La documentación/código host indica:
- Chorus delega identidad en OSAP-Auth.
- Las llamadas autenticadas usan `Authorization: Bearer <access_token>`.
- `GET /api/v1/auth/me` valida el access token.
- `POST /api/v1/auth/refresh` lee la cookie HttpOnly `chorus_refresh`; no se ha verificado un mecanismo de refresh por token en el cuerpo para clientes nativos.
- El host expone handoff y flujo OIDC PKCE, pero el callback móvil y el esquema de deep links deben acordarse.

Por tanto, el prototipo no guarda credenciales ni inventa un mecanismo de autenticación. La capa `api()` usa cookies same-origin y queda pendiente completar el proveedor de sesión móvil con el contrato final. No desplegar ni configurar CORS/orígenes hasta que el entorno responsable del host lo acuerde.

## Contratos de datos que debe confirmar el host

Antes de activar descarga y visor:
1. DTO exacto de `spaces` (se asume `id`, `name`, `space_type`; confirmar).
2. DTO de preparation works (se usan provisionalmente `id`, `title`, `composer`, `event_name`, `event_date`, `status`).
3. DTO de items: debe devolver identidad del item, `work_id`, `resource_id` y un título de presentación estable; confirmar si incluye título de obra, compositor y etiquetas de voz/instrumento.
4. DTO de files: el código actual devuelve `id` (referencia), `file_id`, `purpose`, `name`, `original_name`, `display_name`, `mime_type`, `size_bytes`, `sha256` y `part_label`. No devuelve actualmente `resource_id`, por lo que el móvil no puede asociar con seguridad cada File a la canción (Work/Resource) seleccionada. Solicitud al host: incluir `resource_id` y, preferiblemente, `work_id` en el DTO de archivos. No se debe usar `part_label` como sustituto de esa relación.
5. Confirmar si los archivos se autorizan siempre mediante la ruta anidada del trabajo o si existen archivos por canción/item.
6. Confirmar límites y soporte de Range/resume para ficheros grandes.\n\n### Bloqueo de asociación canción → archivos\n\nLa ruta de archivos está actualmente definida a nivel de trabajo de preparación, mientras que las canciones/items identifican un Resource concreto. El listado de archivos incluye metadatos de File y `part_label`, pero no el `resource_id` asociado. La app móvil no presenta todos los archivos del trabajo como si pertenecieran a cada canción. Hasta que el host exponga esa clave, el visor muestra la relación pendiente; la descarga completa del trabajo puede guardar los archivos del trabajo como conjunto.

## Capacidades requeridas para descarga offline

La primera entrega offline descarga explícitamente un trabajo completo. Para hacerlo con garantías, el host debería exponer en el DTO de archivos:
- `file_id` estable;
- `filename` o `display_name`;
- `purpose` (`score`, `part`, `audio`, `video`, etc.);
- `mime_type`;
- `size_bytes`;
- `checksum_sha256` o ETag/version;
- autorización de descarga por usuario y espacio.

La app descargará en primer plano, guardará metadatos y blobs localmente y permitirá borrar la copia local sin afectar al servidor. En una primera versión no se sincronizarán cambios de gestión offline.

## Catálogo musical (modo “Trabajar con partituras”)

No se conectará a tablas ni se duplicará el catálogo OSAP. Falta identificar, en el host, las rutas de búsqueda de Work, selección de Resource y obtención de Files. Deben confirmarse los endpoints de proxy/contrato existentes antes de implementar esta pantalla.

## Arquitectura local

- Service Worker: shell estático, no respuestas API privadas.
- IndexedDB: espacios, trabajos, items, metadatos de archivos y estado de lectura.
- Object storage local: blobs de PDFs, audio y vídeo (IndexedDB inicialmente; evaluar OPFS según pruebas de dispositivos).
- Los tokens nunca se guardan en IndexedDB.
- El contenido local se considera autorizado según el momento de descarga; una revocación de permisos solo puede conocerse al recuperar conexión.
- En iOS las descargas se harán en primer plano; no se presupone descarga fiable en segundo plano.

## Límites actuales del prototipo

El shell responsive y el almacenamiento IndexedDB están preparados. La autenticación móvil, el contrato de archivos por canción, la descarga completa y el catálogo OSAP permanecen pendientes de validación contra el host. No se debe presentar el prototipo como integración terminada.
