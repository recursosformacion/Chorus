# Chorus Mobile — arquitectura Flutter

## Decisión

La aplicación móvil se desarrolla en Flutter para Android e iOS. El prototipo PWA existente (`index.html`, `mobile.js`, `mobile.css`, `sw.js`) se conserva como referencia funcional; no forma parte del runtime Flutter.

## Límites

- `recursosformacion/Chorus`: cliente móvil Flutter.
- `recursosformacion/ai_chorus`: host, API, identidad, permisos, espacios, trabajos y materiales.
- No se duplican reglas de negocio, tablas ni migraciones del host.

## Capas

- `features/auth`: acceso del usuario.
- `features/home`: selector de modos.
- `features/concerts`: flujo espacio → trabajo → canción.
- `features/viewer`: visor común PDF/audio/vídeo.
- `core/network`: cliente HTTP autenticado.
- `core/storage`: SQLite, sesión segura, descarga autenticada y validación de integridad de archivos.

## Offline-first

SQLite conserva metadatos y posición de lectura. Los binarios se descargan mediante el endpoint autenticado del host, se guardan en el directorio privado de la aplicación y se indexan en SQLite. Desde la lista de trabajos se puede abrir el gestor y seleccionar todos los archivos o una selección parcial. La descarga se realiza en primer plano, sin soporte Range/resume en el host actual. La caché y los archivos descargados quedan aislados por cuenta; al cerrar sesión se eliminan las copias locales para evitar que otro usuario del dispositivo acceda a ellas. En esta primera versión, las operaciones de gestión que cambian datos compartidos requieren conexión.

## Sesión móvil: contrato pendiente

El login host devuelve `access_token`. El refresh actual descrito por el cliente web depende de cookie HttpOnly (`chorus_refresh`); no hay un contrato nativo de refresh confirmado. La app almacena el access token en almacenamiento seguro del sistema. Hasta que el host documente un refresh compatible con clientes nativos, al caducar será necesario iniciar sesión de nuevo. No se simula un refresh inexistente ni se cambia el backend desde este repositorio.

## Relación canción → archivo pendiente

El DTO actual de archivos no incluye `resource_id`, mientras que los items sí identifican el Resource. Por seguridad, el visor no atribuye todos los archivos del trabajo a cada canción. El host debe proporcionar `resource_id` (y preferiblemente `work_id`) en el DTO de archivos.

## Configuración

`flutter run --dart-define=CHORUS_API_BASE_URL=https://host-de-chorus`

La URL por defecto usa el origen actual, útil para pruebas web; para Android/iOS debe indicarse explícitamente. La base actual usa Flutter 3.50.1 y el paquete oficial `material_ui` (la biblioteca Material se desacopló del SDK a partir de Flutter 3.50).


## Visor adaptable

El visor es común a ambos modos de entrada. En pantallas amplias (tablet y móvil apaisado) muestra una columna lateral con las canciones del trabajo y el visor multimedia en el panel principal. En pantallas estrechas mantiene el visor a pantalla completa y ofrece controles de canción anterior/siguiente en la barra superior. El selector horizontal de materiales permite alternar entre los archivos asociados al Resource actual. La posición de página PDF se guarda por cuenta, Resource y archivo.


### Sesión del catálogo OSAP

La búsqueda más reciente se conserva en SQLite local por usuario mediante la caché `catalog.search.session`: criterio, resultados de la página, total y paginación. Al volver a abrir «Trabajar con partituras», la pantalla restaura esa sesión sin repetir la consulta. Una nueva búsqueda sustituye la sesión anterior. Los datos se tratan como caché: el servidor OSAP sigue siendo la fuente de verdad y la ficha completa se vuelve a consultar al seleccionarse un recurso. La expansión de obras y el recurso seleccionado se conservan en memoria mientras vive el proceso; no se consideran estado persistente. Las ocho últimas consultas se guardan por usuario en SQLite y aparecen como accesos rápidos para repetir una búsqueda.


### Controles de lectura

El visor permite activar voluntariamente que la pantalla permanezca encendida durante el ensayo, bloquear la orientación actual (vertical u horizontal) y ocultar la interfaz para ampliar la partitura. Al salir del visor se restablecen la orientación automática, la interfaz del sistema y el comportamiento normal de suspensión. Estas opciones no alteran la página ni el material seleccionado.


### Administración de copias descargadas

La pantalla de contenido descargado agrupa los archivos por trabajo y muestra el espacio ocupado. Permite eliminar un archivo individual o todas las copias de un trabajo, siempre solo en el dispositivo. Antes de mostrar el inventario se depuran registros cuyo fichero físico ya no existe. El índice local conserva nombre, espacio, trabajo y propósito para que el listado no dependa de mostrar identificadores técnicos. Antes de devolver una copia al visor, el servicio comprueba que el fichero exista y, cuando el host o el índice local aportan metadatos, compara el tamaño y calcula SHA-256 en streaming. Una copia ausente, truncada o con hash distinto se elimina junto con su registro local y se informa de que hace falta conexión para recuperarla. La transferencia binaria utiliza el endpoint autenticado confirmado. Como el DTO todavía omite resource_id y sha256, la asociación de archivos a canciones queda pendiente; las descargas se ofrecen por trabajo. En la primera descarga se calcula y almacena un SHA-256 local para detectar alteraciones posteriores, pero la comprobación frente al original del servidor requiere que el host exponga su checksum.
