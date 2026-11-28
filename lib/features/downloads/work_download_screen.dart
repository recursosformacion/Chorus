import 'package:material_ui/material_ui.dart';

import '../../core/network/chorus_api.dart';
import '../../core/storage/file_download_service.dart';
import '../../core/storage/local_database.dart';

class WorkDownloadScreen extends StatefulWidget {
  const WorkDownloadScreen({
    super.key,
    required this.api,
    required this.database,
    required this.space,
    required this.work,
  });

  final ChorusApi api;
  final LocalDatabase database;
  final Map<String, dynamic> space;
  final Map<String, dynamic> work;

  @override
  State<WorkDownloadScreen> createState() => _WorkDownloadScreenState();
}

class _WorkDownloadScreenState extends State<WorkDownloadScreen> {
  late final FileDownloadService _downloads = FileDownloadService(
    api: widget.api,
    database: widget.database,
  );
  List<Map<String, dynamic>> _files = [];
  final Set<String> _selected = {};
  final Set<String> _local = {};
  bool _loading = true;
  bool _downloading = false;
  int _completed = 0;
  int _currentBytes = 0;
  int? _currentTotalBytes;
  String? _error;

  String get _spaceId => widget.space['id'].toString();
  String get _workId => widget.work['id'].toString();

  List<Map<String, dynamic>> _maps(dynamic value) => value is List
      ? value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
      : [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.get(
        '/api/v1/spaces/$_spaceId/preparation-works/$_workId/files',
      );
      _files = _maps(result);
      await widget.database.putJson('files:$_workId', _files);
    } catch (error) {
      if (error is ChorusApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        _files = [];
        _error = error.message;
      } else {
        _files = _maps(await widget.database.getJson('files:$_workId'));
        _error = _files.isEmpty
            ? 'No se han podido consultar los archivos: $error'
            : 'Sin conexión: se muestran los archivos guardados.';
      }
    }

    _selected
      ..clear()
      ..addAll(_files.map((file) => file['file_id']?.toString() ?? '').where((id) => id.isNotEmpty));
    _local.clear();
    for (final file in _files) {
      final id = file['file_id']?.toString();
      if (id == null) continue;
      final cached = await widget.database.findDownload(id);
      if (cached != null) _local.add(id);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _downloadSelected() async {
    final files = _files
        .where((file) => _selected.contains(file['file_id']?.toString()))
        .toList();
    if (files.isEmpty || _downloading) return;

    setState(() {
      _downloading = true;
      _completed = 0;
      _currentBytes = 0;
      _currentTotalBytes = null;
      _error = null;
    });

    for (final file in files) {
      try {
        await _downloads.ensureLocal(
          spaceId: _spaceId,
          workId: _workId,
          file: file,
          spaceName: widget.space['name']?.toString(),
          workTitle: widget.work['title']?.toString(),
          onProgress: (received, total) {
            if (mounted) {
              setState(() {
                _currentBytes = received;
                _currentTotalBytes = total;
              });
            }
          },
        );
        final id = file['file_id']?.toString();
        if (id != null) _local.add(id);
      } catch (error) {
        _error = error.toString();
      }
      if (mounted) {
        setState(() {
          _completed++;
          _currentBytes = 0;
          _currentTotalBytes = null;
        });
      }
    }

    if (mounted) {
      setState(() => _downloading = false);
    }
  }

  String _size(Object? value) {
    final bytes = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final title = (widget.work['title'] ?? 'Trabajo').toString();
    final selectedCount = _selected.length;
    return Scaffold(
      appBar: AppBar(title: Text('Descargar · $title')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  MaterialBanner(
                    content: Text(_error!),
                    actions: [
                      TextButton(onPressed: _load, child: const Text('Reintentar')),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_files.length} archivos · ${_local.length} disponibles sin conexión',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: _downloading
                            ? null
                            : () => setState(() {
                                  if (_selected.length == _files.length) {
                                    _selected.clear();
                                  } else {
                                    _selected
                                      ..clear()
                                      ..addAll(_files.map((f) => f['file_id']?.toString() ?? '').where((id) => id.isNotEmpty));
                                  }
                                }),
                        child: Text(selectedCount == _files.length ? 'Ninguno' : 'Todos'),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'La descarga se realiza por trabajo. El host aún no devuelve resource_id en cada archivo, por lo que la app no los asigna automáticamente a canciones.',
                  ),
                ),
                if (_downloading)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        LinearProgressIndicator(
                          value: _currentTotalBytes != null && _currentTotalBytes! > 0
                              ? _currentBytes / _currentTotalBytes!
                              : null,
                        ),
                        const SizedBox(height: 6),
                        Text('Archivos terminados: $_completed de $selectedCount'),
                        if (_currentTotalBytes != null)
                          Text('${_size(_currentBytes)} de ${_size(_currentTotalBytes)}'),
                      ],
                    ),
                  ),
                Expanded(
                  child: _files.isEmpty
                      ? const Center(child: Text('Este trabajo no tiene archivos adjuntos.'))
                      : ListView.builder(
                          itemCount: _files.length,
                          itemBuilder: (context, index) {
                            final file = _files[index];
                            final id = file['file_id']?.toString() ?? '';
                            final name = file['display_name'] ??
                                file['original_name'] ??
                                file['name'] ??
                                'Archivo';
                            return CheckboxListTile(
                              value: _selected.contains(id),
                              onChanged: _downloading || id.isEmpty
                                  ? null
                                  : (checked) => setState(() {
                                        if (checked == true) {
                                          _selected.add(id);
                                        } else {
                                          _selected.remove(id);
                                        }
                                      }),
                              secondary: Icon(
                                _local.contains(id)
                                    ? Icons.offline_pin
                                    : Icons.cloud_download_outlined,
                              ),
                              title: Text(name.toString()),
                              subtitle: Text(
                                '${file['purpose'] ?? 'Material'} · ${_size(file['size_bytes'])}',
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _downloading || selectedCount == 0
                            ? null
                            : _downloadSelected,
                        icon: const Icon(Icons.download),
                        label: Text('Descargar seleccionados ($selectedCount)'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  }
