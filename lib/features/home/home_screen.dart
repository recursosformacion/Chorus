import 'package:material_ui/material_ui.dart';
import '../../core/network/chorus_api.dart';
import '../../core/storage/local_database.dart';
import '../catalog/score_catalog_screen.dart';
import '../downloads/downloads_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.api, required this.database, required this.onLogout, required this.onPrepareConcerts});
  final ChorusApi api;
  final LocalDatabase database;
  final VoidCallback onLogout;
  final VoidCallback onPrepareConcerts;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chorus'), actions: [IconButton(onPressed: onLogout, tooltip: 'Salir', icon: const Icon(Icons.logout))]),
    body: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1000),
      child: LayoutBuilder(builder: (context, constraints) {
        final availableWidth = (constraints.maxWidth - 40).clamp(0.0, double.infinity);
        final columns = availableWidth >= 640 ? 2 : 1;
        final cardWidth = columns == 2 ? (availableWidth - 14) / 2 : availableWidth;
        return ListView(padding: const EdgeInsets.all(20), children: [
          Text('¿Qué quieres hacer hoy?', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Tus partituras y materiales para ensayos y actuaciones.'),
          const SizedBox(height: 24),
          Wrap(spacing: 14, runSpacing: 14, children: [
            SizedBox(width: cardWidth, child: _ModeCard(icon: Icons.library_music_outlined, title: 'Trabajar con partituras', description: 'Busca obras y consulta sus recursos musicales en OSAP.', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ScoreCatalogScreen(api: api, database: database))))),
            SizedBox(width: cardWidth, child: _ModeCard(icon: Icons.queue_music, title: 'Preparar conciertos', description: 'Selecciona un espacio, un trabajo y sus canciones.', onTap: onPrepareConcerts)),
            SizedBox(width: cardWidth, child: _ModeCard(icon: Icons.download_for_offline_outlined, title: 'Contenido descargado', description: 'Consulta y administra los materiales guardados en este dispositivo.', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DownloadsScreen(database: database))))),
          ]),
        ]);
      }),
    )),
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

