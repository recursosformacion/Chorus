import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../network/chorus_api.dart';
import 'local_database.dart';

class FileDownloadService {
  const FileDownloadService({required this.api, required this.database});
  final ChorusApi api;
  final LocalDatabase database;

  Future<String> ensureLocal({required String spaceId, required String workId, required Map<String, dynamic> file}) async {
    final id = (file['file_id'] ?? file['id'])?.toString();
    if (id == null || id.isEmpty) throw const ChorusApiException('El archivo no tiene un identificador descargable.');
    final existing = await database.findDownload(id);
    if (existing != null) {
      final path = existing['local_path'] as String;
      if (await File(path).exists()) return path;
    }
    throw const ChorusApiException('La ruta de descarga autenticada todavía debe confirmarse con la API de Chorus. No se inventa una ruta de descarga.');
  }
}
