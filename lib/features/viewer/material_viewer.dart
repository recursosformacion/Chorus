import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/network/chorus_api.dart';
import '../../core/storage/file_download_service.dart';
import '../../core/storage/local_database.dart';

class MaterialViewer extends StatefulWidget {
  const MaterialViewer({
    super.key,
    required this.api,
    required this.database,
    required this.space,
    required this.work,
    required this.song,
    this.songs = const [],
    this.songIndex = 0,
  });

  final ChorusApi api;
  final LocalDatabase database;
  final Map<String, dynamic> space, work, song;
  final List<Map<String, dynamic>> songs;
  final int songIndex;

  @override
  State<MaterialViewer> createState() => _MaterialViewerState();
}

class _MaterialViewerState extends State<MaterialViewer> {
  late final FileDownloadService _downloads = FileDownloadService(api: widget.api, database: widget.database);
  final AudioPlayer _audio = AudioPlayer();
  late Map<String, dynamic> _song;
  late int _songIndex;
  List<Map<String, dynamic>> _files = [];
  Map<String, dynamic>? _selected;
  PdfControllerPinch? _pdfController;
  VideoPlayerController? _videoController;
  bool _loading = true;
  bool _busy = false;
  bool _keepScreenOn = false;
  bool _orientationLocked = false;
  bool _immersive = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _songIndex = widget.songIndex;
    _song = widget.song;
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _files = []; _selected = null; _message = null; });
    await _clearPlayer();
    final workId = widget.work['id'].toString();
    try {
      final data = await widget.api.get('/api/v1/spaces/${widget.space['id']}/preparation-works/$workId/files');
      final all = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      await widget.database.putJson('files:$workId', all);
      _filesForSong(all);
    } catch (e) {
      if (e is ChorusApiException && (e.statusCode == 401 || e.statusCode == 403)) {
        _files = [];
        _message = e.message;
      } else {
        final cached = await widget.database.getJson('files:$workId');
        final all = cached is List ? cached.whereType<Map>().map((x) => Map<String, dynamic>.from(x)).toList() : <Map<String, dynamic>>[];
        _filesForSong(all);
        if (_files.isEmpty) _message = 'No se han podido consultar archivos: $e';
        else _message = 'Sin conexión: usando los archivos guardados.';
      }
    }
    if (mounted) setState(() => _loading = false);
    if (_files.isNotEmpty) await _openFile(_files.first);
  }

  void _filesForSong(List<Map<String, dynamic>> all) {
    final resourceId = _song['resource_id']?.toString();
    _files = resourceId == null ? [] : all.where((file) => file['resource_id']?.toString() == resourceId).toList();
    if (resourceId == null) {
      _message = 'El host aún no incluye resource_id en los archivos. No es seguro atribuirlos a esta canción.';
    } else if (_files.isEmpty) {
      _message = 'No hay materiales asociados a esta canción.';
    }
  }

  Future<void> _changeSong(int index) async {
    if (index < 0 || index >= widget.songs.length || index == _songIndex || _busy) return;
    setState(() { _songIndex = index; _song = widget.songs[index]; _files = []; _selected = null; _message = null; _loading = true; });
    await _load();
  }

  Future<void> _clearPlayer() async {
    await _audio.stop();
    await _videoController?.dispose();
    _videoController = null;
    _pdfController?.dispose();
    _pdfController = null;
  }

  Future<void> _toggleKeepScreenOn() async {
    final next = !_keepScreenOn;
    setState(() => _keepScreenOn = next);
    if (next) {
      await WakelockPlus.enable();
    } else {
      await WakelockPlus.disable();
    }
  }

  Future<void> _toggleOrientationLock() async {
    if (_orientationLocked) {
      await SystemChrome.setPreferredOrientations(const []);
      if (mounted) setState(() => _orientationLocked = false);
      return;
    }
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    await SystemChrome.setPreferredOrientations(landscape
        ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : const [DeviceOrientation.portraitUp]);
    if (mounted) setState(() => _orientationLocked = true);
  }

  Future<void> _toggleImmersive() async {
    final next = !_immersive;
    await SystemChrome.setEnabledSystemUIMode(
      next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    if (mounted) setState(() => _immersive = next);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _audio.dispose();
    _videoController?.dispose();
    _pdfController?.dispose();
    super.dispose();
  }

  Future<void> _openFile(Map<String, dynamic> file) async {
    if (mounted) setState(() { _busy = true; _selected = file; _message = null; });
    await _clearPlayer();
    try {
      final path = await _downloads.ensureLocal(
        spaceId: widget.space['id'].toString(),
        workId: widget.work['id'].toString(),
        file: file,
      );
      final mime = (file['mime_type'] ?? '').toString().toLowerCase();
      final name = (file['original_name'] ?? file['name'] ?? file['display_name'] ?? '').toString().toLowerCase();
      if (mime.contains('pdf') || name.endsWith('.pdf')) {
        final resourceId = _song['resource_id']?.toString();
        final fileId = (file['file_id'] ?? file['id']).toString();
        final page = resourceId == null ? null : await widget.database.readPage(userKey: widget.database.ownerKey, resourceId: resourceId, fileId: fileId);
        _pdfController = PdfControllerPinch(document: PdfDocument.openFile(path), initialPage: page ?? 1);
      } else if (mime.startsWith('audio/') || file['purpose'] == 'audio' || RegExp(r'\.(mp3|m4a|aac|wav|ogg|flac)$').hasMatch(name)) {
        await _audio.setFilePath(path);
      } else if (mime.startsWith('video/') || file['purpose'] == 'video' || RegExp(r'\.(mp4|mov|m4v|webm)$').hasMatch(name)) {
        final controller = VideoPlayerController.file(File(path));
        await controller.initialize();
        _videoController = controller;
      } else {
        _message = 'Formato no reconocido: $name';
      }
    } catch (e) {
      _message = 'No se ha podido abrir el material: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _viewerBody() {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_message != null && _pdfController == null && _videoController == null && _audio.processingState == ProcessingState.idle) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_message!, textAlign: TextAlign.center)));
    }
    if (_pdfController != null) {
      return PdfViewPinch(
        controller: _pdfController!,
        onPageChanged: (page) {
          final resourceId = _song['resource_id']?.toString();
          final fileId = (_selected?['file_id'] ?? _selected?['id'])?.toString();
          if (resourceId != null && fileId != null) {
            widget.database.saveReadingPosition(userKey: widget.database.ownerKey, resourceId: resourceId, fileId: fileId, page: page);
          }
        },
      );
    }
    if (_videoController != null) {
      return Center(child: AspectRatio(
        aspectRatio: _videoController!.value.aspectRatio,
        child: Stack(alignment: Alignment.center, children: [
          VideoPlayer(_videoController!),
          IconButton.filledTonal(
            iconSize: 48,
            onPressed: () {
              if (_videoController!.value.isPlaying) {
                _videoController!.pause();
              } else {
                _videoController!.play();
              }
              setState(() {});
            },
            icon: Icon(_videoController!.value.isPlaying ? Icons.pause : Icons.play_arrow),
          ),
        ]),
      ));
    }
    if (_selected != null && _audio.processingState != ProcessingState.idle) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.graphic_eq, size: 72),
        const SizedBox(height: 12),
        Text((_selected!['display_name'] ?? _selected!['name'] ?? 'Audio').toString()),
        StreamBuilder<Duration>(
          stream: _audio.positionStream,
          builder: (context, snapshot) => Text(_duration(snapshot.data ?? Duration.zero)),
        ),
        StreamBuilder<PlayerState>(
          stream: _audio.playerStateStream,
          builder: (context, snapshot) => IconButton.filledTonal(
            iconSize: 52,
            onPressed: () => snapshot.data?.playing == true ? _audio.pause() : _audio.play(),
            icon: Icon(snapshot.data?.playing == true ? Icons.pause : Icons.play_arrow),
          ),
        ),
      ]));
    }
    return const Center(child: Text('Selecciona un material.'));
  }

  String _duration(Duration d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _songNavigation({bool compact = false}) {
    if (widget.songs.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      if (!compact) const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 8), child: Align(alignment: Alignment.centerLeft, child: Text('CANCIONES', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)))),
      Expanded(child: ListView.builder(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: 6),
        itemCount: widget.songs.length,
        itemBuilder: (context, index) {
          final song = widget.songs[index];
          final title = song['custom_title'] ?? song['title'] ?? song['work_title'] ?? 'Obra musical';
          final selected = index == _songIndex;
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Material(
              color: selected ? Theme.of(context).colorScheme.secondaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                dense: compact,
                selected: selected,
                leading: CircleAvatar(radius: 16, child: Text('${index + 1}')),
                title: Text(title.toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => _changeSong(index),
              ),
            ),
          );
        },
      )),
    ]);
  }

  Widget _materialSelector() {
    if (_files.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        itemCount: _files.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) => ChoiceChip(
          selected: identical(_selected, _files[index]),
          label: Text((_files[index]['display_name'] ?? _files[index]['name'] ?? 'Archivo ${index + 1}').toString()),
          onSelected: (_) => _openFile(_files[index]),
        ),
      ),
    );
  }

  Widget _workspace({bool immersive = false}) => Column(children: [
    if (_message != null && !immersive) Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 2), child: Text(_message!, style: Theme.of(context).textTheme.bodySmall)),
    if (!immersive) _materialSelector(),
    Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _viewerBody()),
  ]);

  @override
  Widget build(BuildContext context) {
    final title = _song['custom_title'] ?? _song['title'] ?? _song['work_title'] ?? 'Obra';
    return Scaffold(
      appBar: _immersive ? null : AppBar(
        title: Text(title.toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Canción anterior', onPressed: _songIndex > 0 && !_busy ? () => _changeSong(_songIndex - 1) : null, icon: const Icon(Icons.skip_previous)),
          PopupMenuButton<String>(
            tooltip: 'Opciones del visor',
            onSelected: (value) {
              if (value == 'screen') _toggleKeepScreenOn();
              if (value == 'orientation') _toggleOrientationLock();
              if (value == 'immersive') _toggleImmersive();
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'screen', child: Row(children: [Icon(_keepScreenOn ? Icons.light_mode : Icons.light_mode_outlined), const SizedBox(width: 12), Text(_keepScreenOn ? 'Permitir suspensión' : 'Mantener pantalla encendida')])),
              PopupMenuItem(value: 'orientation', child: Row(children: [Icon(_orientationLocked ? Icons.screen_lock_rotation : Icons.screen_rotation), const SizedBox(width: 12), Text(_orientationLocked ? 'Desbloquear orientación' : 'Bloquear orientación')])),
              const PopupMenuItem(value: 'immersive', child: Row(children: [Icon(Icons.fullscreen), SizedBox(width: 12), Text('Ocultar interfaz')])),
            ],
          ),
          IconButton(tooltip: 'Canción siguiente', onPressed: _songIndex < widget.songs.length - 1 && !_busy ? () => _changeSong(_songIndex + 1) : null, icon: const Icon(Icons.skip_next)),
        ],
      ),
      floatingActionButton: _immersive ? FloatingActionButton.small(onPressed: _toggleImmersive, tooltip: 'Mostrar interfaz', child: const Icon(Icons.fullscreen_exit)) : null,
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 850;
        if (wide && !_immersive) {
          return Row(children: [
            SizedBox(width: 280, child: DecoratedBox(
              decoration: BoxDecoration(border: Border(right: BorderSide(color: Theme.of(context).dividerColor))),
              child: _songNavigation(),
            )),
            Expanded(child: _workspace()),
          ]);
        }
        return _workspace(immersive: _immersive);
      }),
    );
  }
}
