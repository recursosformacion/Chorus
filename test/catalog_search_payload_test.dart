import 'package:flutter_test/flutter_test.dart';
import 'package:chorus_mobile/features/catalog/catalog_search_payload.dart';

void main() {
  group('CatalogSearchPayload', () {
    test('unwraps the Chorus success/data envelope and reads pagination', () {
      final payload = CatalogSearchPayload.fromResponse({
        'success': true,
        'data': {
          'status': 'done',
          'total': 43,
          'page': 2,
          'limit': 20,
          'results': [
            {'work': {'title': 'Sinfonía n.º 5'}},
          ],
        },
      });

      expect(payload.total, 43);
      expect(payload.page, 2);
      expect(payload.pageSize, 20);
      expect(payload.totalPages, 3);
      expect(payload.hasPreviousPage, isTrue);
      expect(payload.hasNextPage, isTrue);
      expect(payload.results, hasLength(1));
      expect(payload.results.single['work']['title'], 'Sinfonía n.º 5');
    });

    test('accepts a direct result list and uses requested pagination defaults', () {
      final payload = CatalogSearchPayload.fromResponse(
        [
          {'title': 'Obra'},
        ],
        requestedPage: 3,
        requestedPageSize: 10,
      );

      expect(payload.total, 1);
      expect(payload.page, 3);
      expect(payload.pageSize, 10);
      expect(payload.totalPages, 1);
      expect(payload.hasPreviousPage, isTrue);
      expect(payload.hasNextPage, isFalse);
    });

    test('accepts request_id and server-reported page counts', () {
      final payload = CatalogSearchPayload.fromResponse({
        'request_id': 'request-456',
        'status': 'queued',
        'total_count': 101,
        'current_page': 2,
        'pageSize': 25,
        'total_pages': 5,
      });

      expect(payload.searchId, 'request-456');
      expect(payload.status, 'queued');
      expect(payload.total, 101);
      expect(payload.page, 2);
      expect(payload.pageSize, 25);
      expect(payload.totalPages, 5);
      expect(payload.hasNextPage, isTrue);
    });

    test('uses safe defaults for invalid requested and returned page sizes', () {
      final payload = CatalogSearchPayload.fromResponse(
        {'total': 4, 'limit': 0, 'page': -1},
        requestedPage: 0,
        requestedPageSize: 0,
      );

      expect(payload.page, 1);
      expect(payload.pageSize, 20);
      expect(payload.totalPages, 1);
    });

    test('clamps progress and retains the asynchronous search identifier', () {
      final payload = CatalogSearchPayload.fromResponse({
        'search_id': 'search-123',
        'status': 'running',
        'progress': 130,
      });

      expect(payload.searchId, 'search-123');
      expect(payload.status, 'running');
      expect(payload.progress, 100);
    });

    test('ignores malformed result entries instead of crashing', () {
      final payload = CatalogSearchPayload.fromResponse({
        'total': 2,
        'results': [
          {'title': 'Correcta'},
          'dato inesperado',
          null,
        ],
      });

      expect(payload.results, hasLength(1));
      expect(payload.results.single['title'], 'Correcta');
    });
  });

  group('uniqueCatalogRepresentations', () {
    test('removes duplicates by stable representation id preserving order', () {
      final unique = uniqueCatalogRepresentations([
        {'id': 'r1', 'format': 'pdf'},
        {'id': 'r1', 'format': 'pdf'},
        {'id': 'r2', 'format': 'mxl'},
      ]);

      expect(unique, hasLength(2));
      expect(unique.first['id'], 'r1');
      expect(unique.last['id'], 'r2');
    });

    test('uses resource metadata when no representation id exists', () {
      final unique = uniqueCatalogRepresentations([
        {
          'provider': 'A',
          'metadata': {'resource_id': 'resource-1'},
        },
        {
          'provider': 'B',
          'metadata': {'resource_id': 'resource-1'},
        },
        {
          'provider': 'B',
          'metadata': {'resource_id': 'resource-2'},
        },
      ]);

      expect(unique, hasLength(2));
    });

    test('deduplicates using representation_id when id is absent', () {
      final unique = uniqueCatalogRepresentations([
        {'representation_id': 'rep-1', 'format': 'pdf'},
        {'representation_id': 'rep-1', 'format': 'mxl'},
      ]);

      expect(unique, hasLength(1));
      expect(unique.single['format'], 'pdf');
    });

    test('does not collapse entries without a stable identity', () {
      final unique = uniqueCatalogRepresentations([
        {'format': 'pdf'},
        {'format': 'pdf'},
      ]);

      expect(unique, hasLength(2));
    });
  });
}
