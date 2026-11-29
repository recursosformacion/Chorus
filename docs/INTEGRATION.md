# Integración móvil con Chorus host

Documento revisado contra el host el **2026-11-28**. El host es la autoridad para
identidad, permisos, espacios, trabajos, materiales y pagos. La app móvil no replica esas
reglas.

## Endpoints

| Uso móvil | Método y ruta |
|---|---|
| Login web/PWA | `POST /api/v1/auth/login` |
| Login nativo | `POST /api/v1/auth/native/login` |
| Refresh nativo | `POST /api/v1/auth/refresh/native` |
| Logout nativo | `POST /api/v1/auth/native/logout` |
| Perfil / validar sesión | `GET /api/v1/auth/me` |
| Logout web | `POST /api/v1/auth/logout` |
| Refresh web | `POST /api/v1/auth/refresh` (cookie HttpOnly `chorus_refresh`) |
| Listar espacios | `GET /api/v1/spaces` |
| Agenda (grupos, eventos, perfil musical) | `GET /api/v1/agenda` |
| Trabajos de un espacio | `GET /api/v1/spaces/{space_id}/preparation-works` |
| Canciones/items | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/items` |
| Archivos del trabajo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files` |
| Descargar archivo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files/{file_id}/download` |
| Abrir/streaming de archivo | `GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files/{file_id}/view` |
| Buscar en catálogo OSAP | `POST /api/v1/catalog/searches` |
| Consultar búsqueda | `GET /api/v1/catalog/searches/{search_id}` |
| Consultar ficha de recurso OSAP | `GET /api/v1/catalog/representations/{representation_id}` |
| Directorio de grupos | `GET /api/v1/groups/directory` |
| Solicitar acceso / unirse | `POST /api/v1/groups/join` |
| Mi voz/sección en un grupo | `PATCH /api/v1/groups/{group_id}/members/@me` |
| Solicitudes pendientes (gestor) | `GET /api/v1/groups/{group_id}/join-requests` |
| Aprobar/rechazar solicitud (gestor) | `POST /api/v1/groups/{group_id}/join-requests/{user_sub}/approve|reject` |

Existen variantes históricas por grupo (`/api/v1/groups/{group_id}/preparation-works/...`)
que el host mantiene por compatibilidad. Para clientes nuevos, usar siempre las rutas por
`space_id`.

## Identidad y sesión móvil

Los clientes nativos usan los endpoints `native` y **no** dependen de cookies:

- `POST /api/v1/auth/native/login` → `access_token`, `refresh_token`, `user_id`, `roles`,
  `email_verified`, `onboarding` y `onboarding_url`. No establece cookies.
- `POST /api/v1/auth/refresh/native` con `{ "refresh_token": "..." }` → nuevos
  `access_token` y `refresh_token` (rotación). Si el refresh no es válido, `401`.
- `POST /api/v1/auth/native/logout` con `Authorization: Bearer` revoca la sesión de acceso.
  El cliente debe borrar sus tokens locales.

El `access_token` y el `refresh_token` se guardan en almacenamiento seguro. La app renueva
automáticamente al recibir `401` y reintenta una vez. El login web sigue usando cookies
HttpOnly (`chorus_access`, `chorus_refresh`) y no debe usarse desde clientes nativos.

La pantalla de alta es **solo de osap-auth**. Chorus no la replica: cuando
`onboarding.required` sea `true`, la app debe abrir `onboarding_url` en el navegador
externo. Al terminar, el usuario vuelve a iniciar sesión; ya no habrá onboarding pendiente.

## Contratos de datos

### Space

```json
{
  "id": "string",
  "space_type": "personal|group|project",
  "owner_sub": "string|null",
  "group_id": "string|null",
  "name": "string",
  "description": "string|null",
  "created_at": "ISO-8601",
  "updated_at": "ISO-8601",
  "my_voice_label": "string|null",
  "my_voice_code": "string|null",
  "my_section_id": "string|null",
  "my_is_section_leader": true
}
```

Cada grupo del que el usuario es miembro expone automáticamente su espacio
`space_type="group"` en `GET /api/v1/spaces`; no hay que crear un proyecto por grupo. Las
obras cuelgan de ese espacio. `my_voice_*`, `my_section_id` y `my_is_section_leader` se
rellenan para espacios de grupo; en personales/proyectos privados son `null`/`false`.

### Preparation work

```json
{
  "id": "string",
  "space_id": "string",
  "title": "string",
  "composer": "string|null",
  "folder_path": "string|null",
  "status": "string",
  "destination_type": "string",
  "event_name": "string|null",
  "event_date": "string|null",
  "notes": "string|null",
  "created_by": "string",
  "created_at": "ISO-8601",
  "updated_at": "ISO-8601"
}
```

### Item (canción/recurso del trabajo)

```json
{
  "id": "string",
  "preparation_work_id": "string",
  "work_id": "string|null",
  "resource_id": "string|null",
  "voice_label": "string|null",
  "instrument": "string|null",
  "custom_title": "string|null",
  "work_title": "string|null",
  "composer": "string|null",
  "resource_title": "string|null",
  "resource_type": "string|null",
  "version_label": "string|null",
  "part_label": "string|null",
  "display_title": "string|null",
  "sort_order": 0,
  "status": "string",
  "notes": "string|null",
  "created_at": "ISO-8601",
  "updated_at": "ISO-8601"
}
```

### File

```json
{
  "id": "string",
  "preparation_work_id": "string|null",
  "file_id": "string",
  "preparation_work_item_id": "string|null",
  "resource_id": "string|null",
  "work_id": "string|null",
  "name": "string",
  "original_name": "string|null",
  "display_name": "string|null",
  "mime_type": "string",
  "size_bytes": 12345,
  "sha256": "hex|null",
  "part_label": "string|null",
  "purpose": "score|part|midi|audio|video|reference|other",
  "sort_order": 0,
  "created_at": "ISO-8601"
}
```

Los DTO de archivo incluyen `preparation_work_item_id`, `resource_id`, `work_id` y
`sha256`. La asociación explícita canción→archivo se hace mediante
`preparation_work_item_id`: si es `null`, el archivo es general del trabajo; si contiene
un ID, pertenece a ese item. No se debe deducir esa relación a partir del nombre,
`part_label` ni de `resource_id`. El host valida que el item pertenezca al mismo trabajo.

## Descarga y visor

- `.../files/{file_id}/download` devuelve el binario con `Content-Disposition: attachment`.
- `.../files/{file_id}/view` sirve en línea y `.../download` también admite `Range`.
  Respuestas: `200` completa, `206` parcial y `416` si el rango no es satisfacible.
  Se devuelven `Accept-Ranges`, `Content-Range` y `Content-Length` cuando corresponde.
- El proxy `/api/v1/catalog/representations/{representation_id}/download` reenvía
  `Range` a OSAP y propaga `206`/`416` cuando el origen lo soporta.
- Ambas rutas exigen `Authorization: Bearer` y revalidan permisos y restricción de sección
  en el momento de la descarga. La app no debe construir URLs de OSAP ni de proveedores.
- El host filtra los archivos por grupo/sección del recurso; un archivo restringido a otra
  sección no aparece en la lista.
- La app móvil implementa la descarga en `FileDownloadService` con
  `.../files/{file_id}/download`, streaming a disco y verificación de tamaño/SHA-256.

 
## Errores HTTP relevantes

| Código | Significado y tratamiento en el cliente |
|---|---|
| `400` | Petición inválida; incluye asociación de item que no pertenece al trabajo. |
| `401` | Token ausente, inválido o caducado. Intentar refresh nativo una sola vez; si falla, solicitar nuevo login. |
| `403` | Usuario sin permiso o acceso denegado por restricción de sección. No usar una copia cacheada para eludirlo cuando hay conexión. |
| `404` | Espacio, trabajo, item, archivo o representación inexistente. |
| `416` | Rango de bytes no satisfacible; reiniciar la lectura/descarga con un rango válido. |
| `422` | DTO o parámetros no válidos. |
| `502` | Proxy OSAP no disponible o respuesta upstream no binaria. |
| `503` | Servicio dependiente no configurado/no disponible. |

En las respuestas JSON el detalle del error puede venir en `detail` o `message`. En
descargas binarias, no tratar una respuesta JSON/HTML como si fuese el fichero solicitado.

## Permisos relevantes

- **Gestor / director musical:** crean, editan y quitan obras de preparación.
- **Jefe/a de sección:** crea, edita y quita obras y sus archivos/ítems. Es un rol musical
  del catálogo existente; el host lo expone y lo aplica en servidor.
- **Miembro:** consulta y trabaja; no modifica la preparación.
- Las restricciones de sección se revalidan en cada lectura/descarga.

## Membresía, voz e instrumento

- `GET /api/v1/groups/directory` devuelve `id`, `name`, `kind`, `joined`, `pending` y
  `sections[{id,name}]`.
- `POST /api/v1/groups/join` acepta `group_id`, `code` (opcional), `section_id`,
  `voice_label`. Con código válido el alta es inmediata; sin código queda `pending` y el
  gestor debe aprobarla.
- `PATCH /api/v1/groups/{group_id}/members/@me` actualiza `voice_label`, `voice_code` y
  `section_id` del propio usuario. Se puede usar para preseleccionar su parte en el visor.
- `GET /api/v1/agenda` incluye en cada grupo `my_voice_label`, `my_voice_code`,
  `my_section_id`, `my_section_name`, `my_is_section_leader`, `my_join_method`,
  `my_requested_at` y la lista `pending_requests`.

## Catálogo OSAP y visor

El modo Trabajar con partituras permite buscar en el catálogo, ver resultados agrupados por
Work, consultar la ficha de cada recurso y recorrer páginas. La app normaliza el sobre
`success/data`, elimina duplicados solo con identificador estable (`id`, URL o referencia de
recurso) y muestra `progress`. La búsqueda envía `query`, `limit` y `page`; la paginación usa
`total`.

Para abrir o descargar una representación elegida en la búsqueda del catálogo, usar
`GET /api/v1/catalog/representations/{representation_id}/download`. Es un proxy autenticado
de Chorus a OSAP: reenvía el Bearer, entrega el binario en streaming y puede reenviar
`Range`; no crea copias en Chorus ni expone rutas de almacenamiento. La app no debe llamar
directamente a OSAP ni construir URLs de proveedor.

## Offline-first

- SQLite conserva espacios, trabajos, items, metadatos de archivos y posiciones de lectura.
- Los binarios se guardan en el directorio privado de la app y se indexan en SQLite.
- La descarga binaria está implementada en `FileDownloadService`; se guarda `sha256` y se
  verifica tamaño/checksum.
- Eliminar una copia local nunca elimina el material del servidor.
- Las operaciones de gestión que modifican datos compartidos requieren conexión.
- Los permisos revocados solo se conocen al reconectar; el contenido offline se autorizó en
  el momento de la descarga.
- En iOS no se presupone descarga fiable en segundo plano; la inicial se hace en primer
  plano.

## Necesidades detectadas y resueltas (2026-11-28)

- **Autenticación nativa:** la app guardaba solo `access_token` y caducaba a los 15 min.
  Ahora usa `native/login` y `refresh/native`, guarda el refresh token en
  `flutter_secure_storage` y reintenta una vez tras un `401`.
- **Onboarding:** la app lanzaba un error genérico. Ahora muestra el aviso y abre
  `onboarding_url` en el navegador externo; al volver, el usuario inicia sesión de nuevo.
- **Descarga real:** `FileDownloadService` descarga por
  `/api/v1/spaces/{space}/preparation-works/{work}/files/{file}/download`, con streaming,
  progreso y verificación de integridad.
- **Ficha de recurso OSAP:** el texto que decía que Chorus no tenía endpoint binario estaba
  obsoleto; se ha corregido.
- **Permisos:** la jefatura de sección ya puede crear/editar/quitar preparación; la app no
  replica esa regla, usa los DTOs y deja que el host autorice.

Pendiente en la app, no bloqueante para el host:

- UI de unirse a grupo / solicitar acceso y editar voz/sección propia.
- Push notifications de nuevas obras o eventos.
- Política de conflicto offline si se habilitan ediciones de gestión sin conexión.

## Prototipo anterior

Los archivos `index.html`, `mobile.js`, `mobile.css`, `manifest.webmanifest` y `sw.js`
corresponden al prototipo PWA inicial. Se conservan como referencia de flujo y diseño, pero
la aplicación objetivo es Flutter.

## Checklist de integración

- [x] DTO de archivo con `resource_id`, `work_id` y `sha256`.
- [x] Endpoints `download`/`view` con Range y autorización revalidada.
- [x] Espacios de grupo automáticos en `GET /api/v1/spaces`.
- [x] Voz/sección/jefatura de sección expuestas al cliente y usadas por la app.
- [x] Refresh token nativo en JSON (`native/login`, `refresh/native` y `native/logout`).
- [x] Onboarding delegado a osap-auth con `onboarding_url`.
- [ ] Contrato de push notifications (si se necesita aviso de nueva obra/evento).
- [ ] Política de conflicto offline para ediciones de gestión (hoy requieren conexión).
