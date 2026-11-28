import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../core/storage/local_database.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.database, required this.onLogout, required this.onPrepareConcerts});
  final LocalDatabase database;
  final VoidCallback onLogout;
  final VoidCallback onPrepareConcerts;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Chorus'),
      actions: [IconButton(onPressed: onLogout, tooltip: 'Salir', icon: const Icon(Icons.logout))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 680 ? 2 : 1;
          final cardWidth = columns == 2 ? (constraints.maxWidth - 14) / 2 : constraints.maxWidth;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('¿Qué quieres hacer hoy?', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Tus partituras y materiales para ensayos y actuaciones.'),
              const SizedBox(height: 24),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(width: cardWidth, child: _ModeCard(
                    icon: Icons.library_music_outlined,
                    title: 'Trabajar con partituras',
                    description: 'Busca obras y consulta sus recursos musicales.',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _PendingScreen(title: 'Trabajar con partituras', message: 'La integración del catálogo OSAP se abordará cuando estén cerradas sus rutas móviles.'))),
                  )),
                  SizedBox(width: cardWidth, child: _ModeCard(
                    icon: Icons.queue_music,
                    title: 'Preparar conciertos',
                    description: 'Selecciona un espacio, un trabajo y sus canciones.',
                    onTap: onPrepareConcerts,
                  )),
                  SizedBox(width: cardWidth, child: _ModeCard(
                    icon: Icons.download_for_offline_outlined,
                    title: 'Contenido descargado',
                    description: 'Consulta y administra los materiales guardados en este dispositivo.',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DownloadsScreen(database: database))),
                  )),
                ],
              ),
            ],
          );
        }),
      ),
    ),
  );
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.icon, required this.title, required this.description, required this.onTap});
  final IconData icon;
  final String title, description;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(22), child: Row(children: [
    Icon(icon, size: 34, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 18),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)), const SizedBox(height: 4), Text(description)])),
    const Icon(Icons.chevron_right),
  ]))));
}

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key, required this.database});
  final LocalDatabase database;
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;
  int get _bytes => _items.fold<int>(0, (sum, item) => sum + ((item['size_bytes'] as int?) ?? 0));

  Future<void> _load() async {
    final rows = await widget.database.listDownloads();
    if (mounted) setState(() { _items = rows; _loading = false; });
  }

  Future<void> _remove(Map<String, Object?> item) async {
    final path = item['local_path'] as String?;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
    await widget.database.deleteDownload(item['file_id']! as String);
    await _load();
  }

  String _formatBytes(int bytes) => bytes < 1024 * 1024 ? '${(bytes / 1024).toStringAsFixed(0)} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  void initState() { super.initState(); _load(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Contenido descargado')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: Card(child: ListTile(leading: const Icon(Icons.storage), title: const Text('Almacenamiento utilizado'), subtitle: Text('${_items.length} archivos guardados'), trailing: Text(_formatBytes(_bytes), style: Theme.of(context).textTheme.titleMedium)))),
      Expanded(child: _items.isEmpty ? const Center(child: Text('Todavía no has descargado materiales.')) : ListView.separated(
        itemCount: _items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = _items[index];
          return ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(item['file_id'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${_formatBytes((item['size_bytes'] as int?) ?? 0)} · Trabajo ${item['work_id']}'),
            trailing: IconButton(tooltip: 'Eliminar copia local', icon: const Icon(Icons.delete_outline), onPressed: () => _remove(item)),
          );
        },
      )),
    ]),
  );
}

class _PendingScreen extends StatelessWidget {
  const _PendingScreen({required this.title, required this.message});
  final String title, message;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title)), body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center))));
}
