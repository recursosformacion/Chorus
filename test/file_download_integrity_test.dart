import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chorus_mobile/core/storage/file_download_service.dart';

void main() {
  group('matchesFileIntegrity', () {
    late Directory directory;
    late File file;
    late List<int> bytes;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('chorus-integrity-');
      file = File('${directory.path}/score.pdf');
      bytes = [37, 80, 68, 70, 45, 49, 46, 55, 10, 1, 2, 3];
      await file.writeAsBytes(bytes);
    });

    tearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    test('accepts a copy matching expected size and SHA-256', () async {
      final digest = sha256.convert(bytes).toString();

      expect(
        await matchesFileIntegrity(
          file: file,
          expectedSize: bytes.length,
          expectedSha256: digest,
        ),
        isTrue,
      );
    });

    test('rejects a copy with a different size', () async {
      expect(
        await matchesFileIntegrity(file: file, expectedSize: bytes.length + 1),
        isFalse,
      );
    });

    test('rejects a copy with a different SHA-256', () async {
      expect(
        await matchesFileIntegrity(
          file: file,
          expectedSha256: List.filled(64, '0').join(),
        ),
        isFalse,
      );
    });

    test('accepts existing files when host integrity metadata is absent',
        () async {
      expect(await matchesFileIntegrity(file: file), isTrue);
    });

    test('rejects a missing file', () async {
      await file.delete();
      expect(await matchesFileIntegrity(file: file), isFalse);
    });
  });
}
