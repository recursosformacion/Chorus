import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../network/chorus_api.dart';
import 'local_database.dart';

/// Checks a local copy against the integrity metadata supplied by the host.
Future<bool> matchesFileIntegrity({
  required File file,
  int? expectedSize,
  String? expectedSha256,
}) async {
  if (!await file.exists()) return false;
  if (expectedSize != null && expectedSize > 0) {
    if (await file.length() != expectedSize) return false;
  }
  final checksum = expectedSha256?.trim().toLowerCase();
  if (checksum != null && checksum.isNotEmpty) {
    final actual = await sha256.bind(file.openRead()).first;
    if (actual.toString().toLowerCase() != checksum) return false;
  }
  return true;
}

int? _positiveInt(Object? value) {
  if (value is int && value > 0) return value;
  if (value is num && value > 0) return value.toInt();
  if (value is String) {
    final parsed = int.tryParse(value);
    if (parsed != null && parsed > 0) return parsed;
  }
  return null;
}

String? _nonEmptyString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

class FileDownloadService {
  const FileDownloadService({required this.api, required this.database});

  final ChorusApi api;
  final LocalDatabase database;

  Future<String> ensureLocal({
    required String spaceId,
    required String workId,
    required Map<String, dynamic> file,
    String? spaceName,
    String? workTitle,
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    // The host's id is the preparation_work_files reference. Downloads need
    // the canonical File identifier exposed separately as file_id.
    final fileId = _nonEmptyString(file['file_id']);
    if (fileId == null) {
      throw const ChorusApiException(
        'El host no ha devuelto file_id; no se puede descargar este material.',
      );
    }

    final expectedSize = _positiveInt(file['size_bytes']);
    final expectedSha256 = _nonEmptyString(file['sha256']);
    final existing = await database.findDownload(fileId);
    if (existing != null) {
      final path = _nonEmptyString(existing['local_path']);
      final localFile = path == null ? null : File(path);
      final storedSize = _positiveInt(existing['size_bytes']);
      final storedSha = _nonEmptyString(existing['checksum']);
      if (localFile != null &&
          await matchesFileIntegrity(
            file: localFile,
            expectedSize: expectedSize ?? storedSize,
            expectedSha256: expectedSha256 ?? storedSha,
          )) {
        return localFile.path;
      }
      await database.deleteDownload(fileId);
    }

    final encodedSpace = Uri.encodeComponent(spaceId);
    final encodedWork = Uri.encodeComponent(workId);
    final encodedFile = Uri.encodeComponent(fileId);
    final downloadPath =
        '/api/v1/spaces/$encodedSpace/preparation-works/$encodedWork/files/$encodedFile/download';

    final name = _nonEmptyString(file['original_name']) ??
        _nonEmptyString(file['display_name']) ??
        _nonEmptyString(file['name']) ??
        'material-$fileId';
    final extension = p.extension(p.basename(name));
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'chorus_downloads'));
    await directory.create(recursive: true);
    final localPath = p.join(directory.path, '$fileId$extension');
    final temporaryPath = '$localPath.part';
    final temporaryFile = File(temporaryPath);

    var renamed = false;
    try {
      final receivedSize = await api.downloadToFile(
        downloadPath,
        temporaryFile,
        onProgress: onProgress,
      );
      final actualSize = await temporaryFile.length();
      if (receivedSize != actualSize) {
        throw const ChorusApiException(
          'La transferencia del material quedó incompleta. Inténtalo de nuevo.',
        );
      }
      if (expectedSize != null && actualSize != expectedSize) {
        throw const ChorusApiException(
          'El tamaño recibido no coincide con el indicado por Chorus. '
          'No se ha guardado la copia.',
        );
      }
      if (!await matchesFileIntegrity(
        file: temporaryFile,
        expectedSize: expectedSize ?? actualSize,
        expectedSha256: expectedSha256,
      )) {
        throw const ChorusApiException(
          'El SHA-256 del material descargado no coincide. '
          'No se ha guardado la copia.',
        );
      }

      final actualSha256 = await sha256.bind(temporaryFile.openRead()).first;
      final destination = File(localPath);
      if (await destination.exists()) await destination.delete();
      final saved = await temporaryFile.rename(localPath);
      renamed = true;
      await database.saveDownload(
        fileId: fileId,
        spaceId: spaceId,
        workId: workId,
        localPath: saved.path,
        mimeType: _nonEmptyString(file['mime_type']),
        sizeBytes: actualSize,
        checksum: actualSha256.toString(),
        fileName: p.basename(name),
        purpose: _nonEmptyString(file['purpose']),
        spaceName: spaceName,
        workTitle: workTitle,
      );
      return saved.path;
    } catch (_) {
      if (await temporaryFile.exists()) await temporaryFile.delete();
      if (renamed) {
        final incomplete = File(localPath);
        if (await incomplete.exists()) await incomplete.delete();
      }
      rethrow;
    }
  }
}
