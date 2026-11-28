import 'package:material_ui/material_ui.dart';

import '../../core/network/chorus_api.dart';
import '../../core/storage/local_database.dart';
import 'catalog_search_payload.dart';

class ScoreCatalogScreen extends StatefulWidget {
  const ScoreCatalogScreen({super.key, required this.api, required this.database});

  final ChorusApi api;
  final LocalDatabase database;

  @override
  State<ScoreCatalogScreen> createState() => _ScoreCatalogScreenState();
}

class _ScoreCatalogScreenState extends State<ScoreCatalogScreen> {
  static const int _pageSize = 20;
  // Mantiene la sesión de catálogo al volver desde otras pantallas durante
  // la vida del proceso; los resultados recientes se guardan en la caché SQLite local.
  static String _rememberedQuery = '';
  static CatalogSearchPayload? _rememberedPayload;
  static final Set<String> _expandedWorks = <String>{};
  static String? _selectedRepresentation;
  final TextEditingController _query = TextEditingController();
  CatalogSearchPayload? _payload = _rememberedPayload;
  bool _loading = false;
  String? _error;
  double? _progress;
  List<String> _recentQueries = <String>[];

  @override
  void initState() {
    super.initState();
    _query.text = _rememberedQuery;
    _restoreSession();
    _restoreRecentQueries();
  }

  Future<void> _restoreSession() async {
    try {
      final saved = CatalogSearchPayload.asMap(
        await widget.database.getJson('catalog.search.session'),
      );
      if (saved.isEmpty || !mounted) return;
      final query = saved['query']?.toString() ?? '';
      final rawPayload = saved['payload'];
      if (rawPayload is Map) {
        final restored = CatalogSearchPayload.fromResponse(rawPayload);
        setState(() {
          _query.text = query;
          _rememberedQuery = query;
          _payload = restored;
          _rememberedPayload = restored;
        });
      }
    } catch (_) {
      // Una sesión local dañada no debe impedir consultar el catálogo.
    }
  }

  Future<void> _restoreRecentQueries() async {
    try {
      final saved = await widget.database.getJson('catalog.search.recent');
      if (!mounted || saved is! List) return;
      setState(() => _recentQueries = saved
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .take(8)
          .toList());
    } catch (_) {
      // El historial es auxiliar; no bloquea la búsqueda.
    }
  }

  Future<void> _persistRecentQuery(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final updated = <String>[
      normalized,
      ..._recentQueries.where((value) => value.toLowerCase() != normalized.toLowerCase()),
    ].take(8).toList();
    if (mounted) setState(() => _recentQueries = updated);
    await widget.database.putJson('catalog.search.recent', updated);
  }

  Future<void> _persistSession() async {
    final payload = _payload;
    if (payload == null) return;
    await widget.database.putJson('catalog.search.session', {
      'query': _query.text.trim(),
      'payload': {
        'results': payload.results,
        'total': payload.total,
        'page': payload.page,
        'limit': payload.pageSize,
        if (payload.reportedTotalPages != null)
          'total_pages': payload.reportedTotalPages,
      },
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<dynamic> _waitForSearch(
    dynamic initial, {
    required void Function(double?) onProgress,
  }) async {
    var response = initial;
    var data = CatalogSearchPayload.unwrap(response);
    var result = CatalogSearchPayload.asMap(data);
    final searchId = (result['search_id'] ?? result['request_id'])?.toString();
    final status = result['status'] == null
        ? null
        : result['status'].toString().toLowerCase();
    const activeStatuses = {'queued', 'pending', 'processing', 'running'};
    const completedStatuses = {'done', 'complete', 'completed'};

    if (status == 'error') {
      throw ChorusApiException(
        (result['error'] ?? result['message'] ?? 'OSAP no pudo completar la búsqueda.')
            .toString(),
      );
    }
    if (searchId == null || searchId.isEmpty || !activeStatuses.contains(status)) {
      return response;
    }

    for (var attempt = 0; attempt < 120; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      response = await widget.api.get(
        '/api/v1/catalog/searches/${Uri.encodeComponent(searchId)}',
      );
      data = CatalogSearchPayload.unwrap(response);
      result = CatalogSearchPayload.asMap(data);
      final currentStatus = result['status'] == null
          ? null
          : result['status'].toString().toLowerCase();
      final rawProgress = result['progress'];
      onProgress(rawProgress is num
          ? rawProgress.toDouble().clamp(0, 100).toDouble()
          : null);

      if (completedStatuses.contains(currentStatus)) return response;
      if (currentStatus == 'error') {
        throw ChorusApiException(
          (result['error'] ?? result['message'] ?? 'OSAP no pudo completar la búsqueda.')
              .toString(),
        );
      }
      if (!activeStatuses.contains(currentStatus)) return response;
    }
    throw const ChorusApiException(
      'La búsqueda sigue en curso. Vuelve a intentarlo dentro de unos instantes.',
    );
  }

  Future<void> _search({int page = 1}) async {
    final query = _query.text.trim();
    if (query.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _progress = null;
    });

    try {
      final initial = await widget.api.post(
        '/api/v1/catalog/searches',
        {'query': query, 'limit': _pageSize, 'page': page},
      );
      final response = await _waitForSearch(
        initial,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      final payload = CatalogSearchPayload.fromResponse(
        response,
        requestedPage: page,
        requestedPageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _payload = CatalogSearchPayload(
          results: payload.results,
          total: payload.total,
          page: payload.page,
          pageSize: payload.pageSize,
          reportedTotalPages: payload.reportedTotalPages,
          status: payload.status,
          progress: payload.progress,
          searchId: payload.searchId,
        );
        _rememberedQuery = query;
        _rememberedPayload = _payload;
        _progress = null;
      });
      await _persistSession();
      await _persistRecentQuery(query);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _representations(Map<String, dynamic> item) {
    final values = CatalogSearchPayload.asMap(item)['representations'];
    final representations = values is List
        ? values
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList()
        : <Map<String, dynamic>>[];
    if (representations.isNotEmpty) {
      return uniqueCatalogRepresentations(representations);
    }
    final single = CatalogSearchPayload.asMap(item['representation']);
    return single.isEmpty ? [] : [single];
  }

  String _workTitle(Map<String, dynamic> work) =>
      (work['title'] ?? work['name'] ?? 'Obra sin título').toString();

  String _representationTitle(
    Map<String, dynamic> representation,
    Map<String, dynamic> work,
  ) {
    final metadata = CatalogSearchPayload.asMap(representation['metadata']);
    return (metadata['representation_title'] ??
            representation['title'] ??
            _workTitle(work))
        .toString();
  }

  String? _representationId(Map<String, dynamic> representation) =>
      (representation['id'] ?? representation['representation_id'])?.toString();

  Future<void> _showRepresentation(
    Map<String, dynamic> work,
    Map<String, dynamic> representation,
  ) async {
    final id = _representationId(representation);
    if (mounted) setState(() => _selectedRepresentation = id);
    if (id == null || id.isEmpty) {
      _showDetail(work, representation, null);
      return;
    }
    try {
      final detail = await widget.api.get(
        '/api/v1/catalog/representations/${Uri.encodeComponent(id)}',
      );
      _showDetail(
        work,
        representation,
        CatalogSearchPayload.asMap(CatalogSearchPayload.unwrap(detail)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se ha podido consultar el recurso: $error')),
      );
    }
  }

  void _showDetail(
    Map<String, dynamic> work,
    Map<String, dynamic> representation,
    Map<String, dynamic>? detail,
  ) {
    if (!mounted) return;
    final metadata = CatalogSearchPayload.asMap(detail?['metadata']).isNotEmpty
        ? CatalogSearchPayload.asMap(detail?['metadata'])
        : CatalogSearchPayload.asMap(representation['metadata']);
    final format = detail?['format'] ?? representation['format'];
    final provider = detail?['provider'] ?? representation['provider'];
    final available = detail?['available'] ?? representation['available'];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _representationTitle(representation, work),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(_workTitle(work), style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 16),
                _DetailLine(
                  label: 'Compositor',
                  value: (work['composer'] ?? metadata['composer'])?.toString(),
                ),
                _DetailLine(label: 'Catálogo', value: work['catalogue']?.toString()),
                _DetailLine(label: 'Proveedor', value: provider?.toString()),
                _DetailLine(label: 'Formato', value: format?.toString()),
                _DetailLine(
                  label: 'Disponibilidad',
                  value: available == null
                      ? null
                      : (available == true ? 'Disponible' : 'No disponible'),
                ),
                _DetailLine(
                  label: 'Licencia',
                  value: (metadata['license'] ?? metadata['licence'])?.toString(),
                ),
                _DetailLine(
                  label: 'Instrumentación',
                  value: metadata['instrumentation']?.toString(),
                ),
                _DetailLine(label: 'Voces', value: metadata['voicing']?.toString()),
                if (metadata['license_conflict'] == true)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'Atención: OSAP indica que existe un conflicto en los datos de licencia.',
                      style: TextStyle(color: Colors.deepOrange),
                    ),
                  ),
                const SizedBox(height: 18),
                const Text(
                  'La ficha se consulta desde OSAP. Para abrir o descargar el fichero en el visor móvil, Chorus debe ofrecer un endpoint binario autenticado. No se simula una descarga mientras ese contrato no exista.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payload = _payload;
    final results = payload?.results ?? const <Map<String, dynamic>>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Trabajar con partituras')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catálogo musical OSAP',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    const Text('Busca por título, compositor o número de catálogo.'),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _query,
                            textInputAction: TextInputAction.search,
                            onChanged: (value) {
                              _rememberedQuery = value;
                              _persistSession();
                            },
                            onSubmitted: (_) => _search(),
                            decoration: const InputDecoration(
                              hintText: 'Ej. Beethoven, Sinfonía n.º 5…',
                              prefixIcon: Icon(Icons.search),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _loading ? null : _search,
                          child: const Text('Buscar'),
                        ),
                      ],
                    ),
                    if (_recentQueries.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('Búsquedas recientes', style: Theme.of(context).textTheme.labelLarge),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: _recentQueries.map((recent) => ActionChip(
                          label: Text(recent, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onPressed: _loading ? null : () {
                            _query.text = recent;
                            _search();
                          },
                        )).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              if (_loading)
                LinearProgressIndicator(value: _progress == null ? null : _progress! / 100),
              if (_loading && _progress != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Buscando en OSAP… ${_progress!.round()}%'),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: MaterialBanner(
                    content: Text(_error!),
                    actions: [
                      TextButton(onPressed: _search, child: const Text('Reintentar')),
                    ],
                  ),
                ),
              if (!_loading && _error == null && payload != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${payload.total} resultados · página ${payload.page} de ${payload.totalPages}',
                    ),
                  ),
                ),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            _error != null
                                ? 'No se han podido cargar los resultados.'
                                : payload == null
                                    ? 'Introduce un criterio para consultar el catálogo.'
                                    : 'No se han encontrado obras.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = results[index];
                          final work = CatalogSearchPayload.asMap(item['work']).isNotEmpty
                              ? CatalogSearchPayload.asMap(item['work'])
                              : item;
                          final representations = _representations(item);
                          final workKey = (work['id'] ?? work['work_id'] ?? _workTitle(work)).toString();
                          final subtitle = [
                            work['composer'],
                            work['catalogue'],
                            representations.isEmpty
                                ? 'Sin recursos asociados'
                                : '${representations.length} recursos',
                          ]
                              .where((value) =>
                                  value != null && value.toString().isNotEmpty)
                              .join(' · ');
                          return Card(
                            child: ExpansionTile(
                              initiallyExpanded: _expandedWorks.contains(workKey),
                              onExpansionChanged: (expanded) {
                                if (expanded) {
                                  _expandedWorks.add(workKey);
                                } else {
                                  _expandedWorks.remove(workKey);
                                }
                              },
                              leading: const CircleAvatar(
                                child: Icon(Icons.library_music_outlined),
                              ),
                              title: Text(
                                _workTitle(work),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: subtitle.isEmpty ? null : Text(subtitle),
                              children: representations.isEmpty
                                  ? const [
                                      ListTile(
                                        title: Text(
                                          'OSAP no ha devuelto recursos para esta obra.',
                                        ),
                                      ),
                                    ]
                                  : representations.map((representation) {
                                      final metadata = CatalogSearchPayload.asMap(
                                        representation['metadata'],
                                      );
                                      final detail = [
                                        representation['format'],
                                        representation['provider'],
                                        metadata['instrumentation'],
                                        metadata['voicing'],
                                      ]
                                          .where((value) =>
                                              value != null &&
                                              value.toString().isNotEmpty)
                                          .join(' · ');
                                      return ListTile(
                                        contentPadding: const EdgeInsets.only(
                                          left: 28,
                                          right: 16,
                                        ),
                                        leading: const Icon(Icons.description_outlined),
                                        title: Text(
                                          _representationTitle(representation, work),
                                        ),
                                        subtitle: detail.isEmpty ? null : Text(detail),
                                        selected: _selectedRepresentation != null &&
                                            _selectedRepresentation == _representationId(representation),
                                        trailing: const Icon(Icons.chevron_right),
                                        onTap: () => _showRepresentation(work, representation),
                                      );
                                    }).toList(),
                            ),
                          );
                        },
                      ),
              ),
              if (!_loading && _error == null && payload != null && payload.totalPages > 1)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        OutlinedButton.icon(
                          onPressed: payload.hasPreviousPage
                              ? () => _search(page: payload.page - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                          label: const Text('Anterior'),
                        ),
                        Text('${payload.page} / ${payload.totalPages}'),
                        OutlinedButton.icon(
                          onPressed: payload.hasNextPage
                              ? () => _search(page: payload.page + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                          label: const Text('Siguiente'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Expanded(child: Text(value!)),
        ],
      ),
    );
  }
}
