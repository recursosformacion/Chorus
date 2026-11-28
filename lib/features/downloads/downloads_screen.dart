import 'package:material_ui/material_ui.dart';
import '../../core/storage/local_database.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key, required this.database});
  final LocalDatabase database;
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;
  String? _error;

  int get _bytes => _items.fold<int>(0, (sum, item) => sum + ((item['size_bytes'] as int?) ?? 0));
  Map<String, List<Map<String, Object?>>> get _byWork {
    final grouped = <String, List<Map<String, Object?>>>{};
    for (final item in _items) {
      final key = (item['work_id'] ?? '').toString();
      grouped.putIfAbsent(key, () => []).add(item);
    }
    return grouped;
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      await widget.database.pruneMissingDownloads();
      final rows = await widget.database.listDownloads();
      if (mounted) setState(() { _items = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = 'No se ha podido leer el almacenamiento local: ' + e.toString(); _loading = false; });
    }
  }

  Future<bool> _confirm(String title, String message) async => await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title), content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton.tonal(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar copia')),
      ],
    ),
  ) ?? false;

  Future<void> _removeFile(Map<String, Object?> item) async {
    final name = (item['file_name'] ?? item['file_id']).toString();
    if (!await _confirm('Eliminar material', 'Se eliminará "' + name + '" de este dispositivo. El contenido del servidor no se modifica.')) return;
    try {
      await widget.database.deleteDownload(item['file_id']! as String);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se ha podido eliminar la copia: ' + e.toString())));
    }
  }

  Future<void> _removeWork(String workId, List<Map<String, Object?>> files) async {
    final title = (files.first['work_title'] ?? 'Trabajo ' + workId).toString();
    if (!await _confirm('Eliminar trabajo descargado', 'Se eliminarán ' + files.length.toString() + ' archivos de "' + title + '" de este dispositivo. El trabajo y sus archivos del servidor permanecerán intactos.')) return;
    try {
      await widget.database.removeWorkDownloads(workId);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se ha podido completar la eliminación: ' + e.toString())));
    }
  }

  String _formatBytes(int bytes) => bytes < 1024 * 1024
      ? (bytes / 1024).toStringAsFixed(0) + ' KB'
      : (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';

  @override
  void initState() { super.initState(); _load(); }

  @override
  Widget build(BuildContext context) {
    final groups = _byWork;
    return Scaffold(
      appBar: AppBar(title: const Text('Contenido descargado'), actions: [
        IconButton(tooltip: 'Actualizar', onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
              : Column(children: [
                  Padding(padding: const EdgeInsets.all(16), child: Card(child: ListTile(
                    leading: const Icon(Icons.storage),
                    title: const Text('Almacenamiento utilizado'),
                    subtitle: Text(_items.length.toString() + ' archivos · ' + groups.length.toString() + ' trabajos'),
                    trailing: Text(_formatBytes(_bytes), style: Theme.of(context).textTheme.titleMedium),
                  ))),
                  Expanded(child: groups.isEmpty
                      ? const Center(child: Text('Todavía no has descargado materiales.'))
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                          children: groups.entries.map((entry) {
                            final files = entry.value;
                            final title = (files.first['work_title'] ?? 'Trabajo ' + entry.key).toString();
                            final space = (files.first['space_name'] ?? '').toString();
                            final bytes = files.fold<int>(0, (sum, file) => sum + ((file['size_bytes'] as int?) ?? 0));
                            return Card(clipBehavior: Clip.antiAlias, child: ExpansionTile(
                              leading: const Icon(Icons.library_music_outlined),
                              title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text(files.length.toString() + ' archivos · ' + _formatBytes(bytes) + (space.isEmpty ? '' : ' · ' + space)),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'Gestionar trabajo',
                                onSelected: (value) { if (value == 'remove') _removeWork(entry.key, files); },
                                itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Eliminar todas las copias'))],
                              ),
                              children: files.map((item) {
                                final name = (item['file_name'] ?? item['file_id']).toString();
                                final purpose = (item['purpose'] ?? '').toString();
                                return ListTile(
                                  dense: true,
                                  leading: Icon(purpose == 'audio' ? Icons.audio_file_outlined : purpose == 'video' ? Icons.video_file_outlined : Icons.insert_drive_file_outlined),
                                  title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(_formatBytes((item['size_bytes'] as int?) ?? 0) + ' · ' + (item['mime_type'] ?? 'Archivo').toString()),
                                  trailing: IconButton(tooltip: 'Eliminar copia local', icon: const Icon(Icons.delete_outline), onPressed: () => _removeFile(item)),
                                );
                              }).toList(),
                            ));
                          }).toList(),
                        )),
                ]),
    );
  }
}
