import 'dart:io';

import 'package:crypto/crypto.dart';

import '../network/chorus_api.dart';
import 'local_database.dart';

/// Checks a local copy against the integrity metadata supplied by the host.
/// Missing metadata is tolerated; an available size or SHA-256 is enforced.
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
  }) async {
    final id = (file['file_id'] ?? file['id'])?.toString();
    if (id == null || id.isEmpty) {
      throw const ChorusApiException(
        'El archivo no tiene un identificador descargable.',
      );
    }

    final existing = await database.findDownload(id);
    if (existing != null) {
      final path = _nonEmptyString(existing['local_path']);
      final localFile = path == null ? null : File(path);
      final expectedSize = _positiveInt(file['size_bytes']) ??
          _positiveInt(existing['size_bytes']);
      final expectedSha256 = _nonEmptyString(file['sha256']) ??
          _nonEmptyString(existing['checksum']);

      if (localFile != null &&
          await matchesFileIntegrity(
            file: localFile,
            expectedSize: expectedSize,
            expectedSha256: expectedSha256,
          )) {
        return localFile.path;
      }

      await database.deleteDownload(id);
      throw const ChorusApiException(
        'La copia local falta o no supera la comprobación de integridad '
        '(tamaño o SHA-256). Se ha eliminado del índice local; necesitarás '
        'conexión para descargarla de nuevo.',
      );
    }

    throw const ChorusApiException(
      'La ruta de descarga autenticada todavía debe confirmarse con la API '
      'de Chorus. No se inventa una ruta de descarga.',
    );
  }
}
