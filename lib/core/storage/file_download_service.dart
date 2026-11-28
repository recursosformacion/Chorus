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
    final response = await api.getBytes('/api/v1/spaces/$spaceId/preparation-works/$workId/files/$id/download');
    final root = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(root.path, 'chorus', 'materials', workId));
    await folder.create(recursive: true);
    final displayName = (file['original_name'] ?? file['name'] ?? file['display_name'] ?? 'material_$id').toString();
    final safeName = p.basename(displayName).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final extension = p.extension(safeName);
    final target = p.join(folder.path, '$id${extension.isEmpty ? '' : extension}');
    final output = File(target);
    await output.writeAsBytes(response.bodyBytes, flush: true);
    await database.saveDownload(
      fileId: id,
      spaceId: spaceId,
      workId: workId,
      localPath: target,
      mimeType: response.headers['content-type'] ?? file['mime_type']?.toString(),
      sizeBytes: response.bodyBytes.length,
      checksum: file['sha256']?.toString(),
    );
    return output.path;
  }
}
