# Integración móvil con Chorus host

Documento basado en la lectura del repositorio recursosformacion/ai_chorus. El host es la autoridad para identidad, permisos, espacios, trabajos y materiales. La app móvil no replica esas reglas.

## Endpoints identificados

| Uso móvil | Método y ruta |
|---|---|
| Login | POST /api/v1/auth/login |
| Perfil / validar sesión | GET /api/v1/auth/me |
| Logout | POST /api/v1/auth/logout |
| Refresh web | POST /api/v1/auth/refresh |
| Listar espacios | GET /api/v1/spaces |
| Trabajos de un espacio | GET /api/v1/spaces/{space_id}/preparation-works |
| Canciones/items | GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/items |
| Archivos del trabajo | GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files |
| Descargar archivo del trabajo | GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files/{file_id}/download |
| Buscar en catálogo OSAP | POST /api/v1/catalog/searches |
| Consultar búsqueda | GET /api/v1/catalog/searches/{search_id} |
| Consultar ficha de recurso OSAP | GET /api/v1/catalog/representations/{representation_id} |

Las rutas de catálogo están implementadas como proxy del host Chorus a OSAP. El cliente móvil envía {query, limit, page}, recibe el identificador search_id o request_id y consulta el resultado mientras el estado sea queued, pending, processing o running. Los estados done/completed finalizan la búsqueda y error se presenta como fallo. El parser admite el sobre success/data y distintas convenciones de paginación (total/total_count, limit/page_size/pageSize, total_pages/totalPages), sin inventar resultados cuando faltan datos. Los IDs de OSAP se tratan como referencias opacas; el término representation es el nombre del contrato actual de OSAP y no altera el modelo conceptual V6 Work → Resource → File.

Las rutas deben volver a comprobarse contra el host antes de una publicación móvil. La tabla refleja las rutas identificadas en el código consultado, no una garantía de que estén habilitadas en producción para clientes nativos.

## Identidad y sesión móvil

El login host devuelve access_token; las llamadas protegidas usan Authorization: Bearer. La PWA anterior utiliza POST /api/v1/auth/refresh con cookie HttpOnly chorus_refresh. No se ha identificado un contrato de refresh nativo basado en token.

La implementación Flutter almacena el access token en el almacenamiento seguro del sistema. Hasta que el host documente un mecanismo de renovación para clientes nativos, si el token caduca habrá que iniciar sesión de nuevo. No se guarda la contraseña ni se simula un refresh inexistente. No se modifica el backend desde este repositorio.

Pendiente de acordar con el host:
- mecanismo de refresh/revocación para Android e iOS;
- política de expiración del access token;
- logout e invalidación de sesión en todos los dispositivos;
- futuro login OIDC/social mediante App Links / Universal Links si se requiere.

## Contratos de datos pendientes

1. Spaces: confirmar DTO exacto (el cliente usa provisionalmente id, name, space_type).
2. Preparation works: confirmar DTO y campos de presentación.
3. Items: confirmar identidad del item, work_id, resource_id y título estable.
4. Files: el DTO actual devuelve id (referencia preparation_work_files), file_id (identificador canónico de File), purpose, name, original_name, display_name, mime_type, size_bytes y part_label. No devuelve resource_id ni sha256, aunque este último sí se selecciona en la consulta SQL previa al DTO.
5. Descarga de archivos de Chorus: confirmada la ruta GET /api/v1/spaces/{space_id}/preparation-works/{work_id}/files/{file_id}/download. Requiere Authorization: Bearer y revalida el acceso al espacio, trabajo y sección del archivo. Devuelve binario con MIME y Content-Disposition. Se debe usar file_id, nunca id. La implementación actual no ofrece Range/resume.

### Bloqueo canción → archivo

Los items identifican un Resource concreto, pero el DTO de archivos no devuelve la relación con ese Resource. La app no debe presentar todos los archivos del trabajo como si pertenecieran a cada canción.

Cambios contractuales aún necesarios en el host: incluir resource_id en cada DTO de archivo y exponer sha256. La consulta SQL de listado ya une files con resources y selecciona sha256, pero el DTO final omite ambos campos. Mientras no exista resource_id, la app permite descargar archivos a nivel de trabajo, pero no atribuirlos individualmente a una canción. No se debe inferir esa relación mediante part_label o nombre.

## Catálogo OSAP y visor

El modo Trabajar con partituras permite buscar en el catálogo, ver los resultados agrupados por Work, consultar la ficha de cada recurso y recorrer páginas de resultados. La app muestra el progreso cuando OSAP devuelve `progress`, normaliza el sobre `success/data` y elimina recursos duplicados solo cuando existe un identificador estable (`id`, URL o referencia de recurso en metadata). La búsqueda envía `query`, `limit` y `page`; la paginación utiliza `total` y el tamaño de página devuelto por OSAP. La búsqueda y las fichas pasan por los endpoints de proxy de Chorus descritos arriba. Se han añadido pruebas unitarias del parser y de la deduplicación para evitar que cambios en la forma de respuesta rompan la selección.

Límite actual de integración: el host expone la consulta de metadatos de un recurso, pero no expone un endpoint proxy binario para descargar/abrir ese recurso desde el cliente móvil. OSAP sí tiene una ruta de descarga interna documentada en el código del host, pero el móvil no debe llamarla directamente ni construir URLs de proveedor. Para completar el flujo de abrir una partitura en el visor común, el host debe ofrecer un endpoint autenticado de descarga por ID de recurso, con MIME, nombre de fichero, tamaño, checksum y soporte Range cuando sea posible. Hasta entonces, la app muestra la ficha, pero no simula que el fichero está abierto ni descargado.

El flujo de creación de borradores Chorus (POST /api/v1/drafts y POST /api/v1/drafts/{id}/source) está destinado al editor MuseEncore y no se reutiliza como descarga general de lectura del catálogo.

## Offline-first

- SQLite conserva espacios, trabajos, items, metadatos de archivos y posiciones de lectura.
- Los binarios se guardan en el directorio privado de la app y se indexan en SQLite, con metadatos de nombre, espacio, trabajo y propósito.
- La pantalla de almacenamiento agrupa las copias por trabajo, permite borrar un archivo o todas las copias de un trabajo, y depura referencias a ficheros que ya no existen. Eliminar copias nunca modifica el servidor.
- Antes de abrir una copia local, el cliente comprueba su existencia y contrasta `size_bytes` y `sha256` cuando están disponibles (hash SHA-256 calculado en streaming). Si no coincide, elimina la copia local y su registro para no presentar contenido corrupto como válido.
- La pantalla de descarga permite seleccionar todos los archivos del trabajo o una selección parcial. La app usa el endpoint autenticado confirmado, guarda cada binario en el directorio privado del dispositivo y registra su copia en SQLite. Verifica tamaño y SHA-256 cuando el host los proporciona. El endpoint actual no soporta Range/resume; si se interrumpe una descarga, se descarta el temporal y se puede repetir desde el principio. Eliminar una copia local nunca elimina el material del servidor.
- En la primera versión, las operaciones de gestión que modifican datos compartidos requieren conexión.
- Los permisos revocados solo se pueden conocer al reconectar. El contenido offline se autorizó en el momento de la descarga.
- En iOS no se presupone descarga fiable en segundo plano; la descarga inicial se realiza en primer plano.

## Prototipo anterior

Los archivos index.html, mobile.js, mobile.css, manifest.webmanifest y sw.js corresponden al prototipo PWA inicial. Se conservan como referencia de flujo y diseño, pero la aplicación objetivo es Flutter.
