import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import '../../core/network/chorus_api.dart';
import '../../core/storage/file_download_service.dart';
import '../../core/storage/local_database.dart';

class MaterialViewer extends StatefulWidget {
  const MaterialViewer({super.key, required this.api, required this.database, required this.space, required this.work, required this.song});
  final ChorusApi api;
  final LocalDatabase database;
  final Map<String, dynamic> space, work, song;
  @override
  State<MaterialViewer> createState() => _MaterialViewerState();
}

class _MaterialViewerState extends State<MaterialViewer> {
  late final FileDownloadService _downloads = FileDownloadService(api: widget.api, database: widget.database);
  final AudioPlayer _audio = AudioPlayer();
  List<Map<String, dynamic>> _files = [];
  Map<String, dynamic>? _selected;
  PdfControllerPinch? _pdfController;
  VideoPlayerController? _videoController;
  bool _loading = true;
  bool _busy = false;
  String? _message;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final workId = widget.work['id'].toString();
    try {
      final data = await widget.api.get('/api/v1/spaces/${widget.space['id']}/preparation-works/$workId/files');
      final all = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      await widget.database.putJson('files:$workId', all);
      final resourceId = widget.song['resource_id']?.toString();
      _files = resourceId == null ? [] : all.where((f) => f['resource_id']?.toString() == resourceId).toList();
      if (resourceId == null) _message = 'El host aún no incluye resource_id en los archivos. No es seguro atribuirlos a esta canción.';
      else if (_files.isEmpty) _message = 'No hay materiales asociados a esta canción.';
    } catch (e) {
      if (e is ChorusApiException && (e.statusCode == 401 || e.statusCode == 403)) {
        _files = [];
        _message = e.message;
      } else {
        final cached = await widget.database.getJson('files:$workId');
        final all = cached is List ? cached.whereType<Map>().map((x) => Map<String, dynamic>.from(x)).toList() : <Map<String, dynamic>>[];
        final resourceId = widget.song['resource_id']?.toString();
        _files = resourceId == null ? [] : all.where((f) => f['resource_id']?.toString() == resourceId).toList();
        _message = _files.isEmpty ? 'No se han podido consultar archivos: $e' : 'Sin conexión: usando metadatos guardados.';
      }
    }
    if (mounted) setState(() => _loading = false);
    if (_files.isNotEmpty) _openFile(_files.first);
  }

  Future<void> _clearPlayer() async {
    await _audio.stop();
    await _videoController?.dispose();
    _videoController = null;
    _pdfController?.dispose();
    _pdfController = null;
  }

  @override
  void dispose() {
    _audio.dispose();
    _videoController?.dispose();
    _pdfController?.dispose();
    super.dispose();
  }

  Future<void> _openFile(Map<String, dynamic> file) async {
    setState(() { _busy = true; _selected = file; _message = null; });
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
        final resourceId = widget.song['resource_id']?.toString();
        final fileId = (file['file_id'] ?? file['id']).toString();
        final page = resourceId == null ? null : await widget.database.readPage(userKey: widget.database.ownerKey, resourceId: resourceId, fileId: fileId);
        _pdfController = PdfControllerPinch(document: PdfDocument.openFile(path), initialPage: page ?? 1);
      } else if (mime.startsWith('audio/') || file['purpose'] == 'audio' || RegExp(r'\\.(mp3|m4a|aac|wav|ogg|flac)$').hasMatch(name)) {
        await _audio.setFilePath(path);
      } else if (mime.startsWith('video/') || file['purpose'] == 'video' || RegExp(r'\\.(mp4|mov|m4v|webm)$').hasMatch(name)) {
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

  Future<void> _downloadWholeWork() async {
    setState(() { _busy = true; _message = 'Descargando los materiales del trabajo…'; });
    try {
      final workId = widget.work['id'].toString();
      final data = await widget.api.get('/api/v1/spaces/${widget.space['id']}/preparation-works/$workId/files');
      final all = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      await widget.database.putJson('files:$workId', all);
      for (final file in all) {
        await _downloads.ensureLocal(spaceId: widget.space['id'].toString(), workId: workId, file: file);
      }
      _message = 'Trabajo descargado: ${all.length} archivos guardados en este dispositivo.';
    } catch (e) {
      _message = 'La descarga no se ha completado: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _viewerBody() {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_message != null && _pdfController == null && _videoController == null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_message!, textAlign: TextAlign.center)));
    }
    if (_pdfController != null) return PdfViewPinch(controller: _pdfController!, onPageChanged: (page) { final resourceId = widget.song['resource_id']?.toString(); final fileId = (_selected?['file_id'] ?? _selected?['id'])?.toString(); if (resourceId != null && fileId != null) { widget.database.saveReadingPosition(userKey: widget.database.ownerKey, resourceId: resourceId, fileId: fileId, page: page); } });
    if (_videoController != null) {
      return Center(child: AspectRatio(
        aspectRatio: _videoController!.value.aspectRatio,
        child: Stack(alignment: Alignment.center, children: [
          VideoPlayer(_videoController!),
          IconButton.filledTonal(
            iconSize: 44,
            onPressed: () { if (_videoController!.value.isPlaying) { _videoController!.pause(); } else { _videoController!.play(); } setState(() {}); },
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
            iconSize: 48,
            onPressed: () => snapshot.data?.playing == true ? _audio.pause() : _audio.play(),
            icon: Icon(snapshot.data?.playing == true ? Icons.pause : Icons.play_arrow),
          ),
        ),
      ]));
    }
    return const Center(child: Text('Selecciona un material.'));
  }

  String _duration(Duration d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final title = widget.song['custom_title'] ?? widget.song['title'] ?? widget.song['work_title'] ?? 'Obra';
    return Scaffold(
      appBar: AppBar(
        title: Text(title.toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [IconButton(tooltip: 'Descargar trabajo completo', onPressed: _busy ? null : _downloadWholeWork, icon: const Icon(Icons.download_for_offline_outlined))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              if (_message != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(_message!, style: Theme.of(context).textTheme.bodySmall)),
              if (_files.isNotEmpty) SizedBox(
                height: 58,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(8),
                  itemCount: _files.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => ChoiceChip(
                    selected: identical(_selected, _files[i]),
                    label: Text((_files[i]['display_name'] ?? _files[i]['name'] ?? 'Archivo ${i + 1}').toString()),
                    onSelected: (_) => _openFile(_files[i]),
                  ),
                ),
              ),
              Expanded(child: _viewerBody()),
            ]),
    );
  }
}
