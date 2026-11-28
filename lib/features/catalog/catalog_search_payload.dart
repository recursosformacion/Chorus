/// Normaliza las respuestas del proxy de catálogo OSAP sin asumir que todos
/// los servidores envuelven el resultado de la misma manera.
class CatalogSearchPayload {
  const CatalogSearchPayload({
    required this.results,
    required this.total,
    required this.page,
    required this.pageSize,
    this.reportedTotalPages,
    this.status,
    this.progress,
    this.searchId,
  });

  final List<Map<String, dynamic>> results;
  final int total;
  final int page;
  final int pageSize;
  final int? reportedTotalPages;
  final String? status;
  final double? progress;
  final String? searchId;

  int get totalPages =>
      reportedTotalPages ??
      (total == 0 ? 0 : (total / pageSize).ceil());
  bool get hasPreviousPage => page > 1;
  bool get hasNextPage => page < totalPages;

  static Map<String, dynamic> asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  static dynamic unwrap(dynamic value) {
    final map = asMap(value);
    if (map['success'] == true && map.containsKey('data')) {
      return map['data'];
    }
    return value;
  }

  factory CatalogSearchPayload.fromResponse(dynamic response,
      {int requestedPage = 1, int requestedPageSize = 20}) {
    final data = unwrap(response);
    final map = asMap(data);
    final rawResults = data is List ? data : (map['results'] ?? map['items']);
    final results = rawResults is List
        ? rawResults
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];
    final totalValue = map['total'] ?? map['total_count'] ?? map['totalCount'];
    final sizeValue =
        map['limit'] ?? map['page_size'] ?? map['pageSize'] ?? map['per_page'];
    final pageValue = map['page'] ?? map['current_page'] ?? map['currentPage'];
    final totalPagesValue = map['total_pages'] ?? map['totalPages'];
    final progressValue = map['progress'];
    final safePageSize = sizeValue is num && sizeValue.toInt() > 0
        ? sizeValue.toInt()
        : (requestedPageSize > 0 ? requestedPageSize : 20);
    return CatalogSearchPayload(
      results: results,
      total: totalValue is num && totalValue.toInt() >= 0
          ? totalValue.toInt()
          : results.length,
      page: pageValue is num && pageValue.toInt() > 0
          ? pageValue.toInt()
          : (requestedPage > 0 ? requestedPage : 1),
      pageSize: safePageSize,
      reportedTotalPages: totalPagesValue is num && totalPagesValue.toInt() >= 0
          ? totalPagesValue.toInt()
          : null,
      status: map['status']?.toString(),
      searchId: map['search_id']?.toString() ?? map['request_id']?.toString(),
      progress: progressValue is num
          ? progressValue.toDouble().clamp(0, 100).toDouble()
          : null,
    );
  }
}

/// Devuelve los recursos sin duplicados, conservando el orden del catálogo.
/// Solo deduplica cuando OSAP proporciona una identidad estable.
List<Map<String, dynamic>> uniqueCatalogRepresentations(
    List<Map<String, dynamic>> representations) {
  final seen = <String>{};
  final result = <Map<String, dynamic>>[];
  for (final representation in representations) {
    final metadata = CatalogSearchPayload.asMap(representation['metadata']);
    final candidates = [
      representation['id'],
      representation['representation_id'],
      representation['url'],
      if (metadata['resource_id'] != null) 'resource:${metadata['resource_id']}',
      if (metadata['source_rep_id'] != null) 'source:${metadata['source_rep_id']}',
    ];
    final identity = candidates
        .where((value) => value != null && value.toString().trim().isNotEmpty)
        .map((value) => value.toString())
        .firstOrNull;
    if (identity != null && !seen.add(identity)) continue;
    result.add(representation);
  }
  return result;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
