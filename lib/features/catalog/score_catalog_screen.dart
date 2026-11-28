import 'package:material_ui/material_ui.dart';

import '../../core/network/chorus_api.dart';

class ScoreCatalogScreen extends StatefulWidget {
  const ScoreCatalogScreen({super.key, required this.api});

  final ChorusApi api;

  @override
  State<ScoreCatalogScreen> createState() => _ScoreCatalogScreenState();
}

class _ScoreCatalogScreenState extends State<ScoreCatalogScreen> {
  final TextEditingController _query = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;
  String? _error;
  int? _total;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  dynamic _unwrap(dynamic value) {
    final map = _map(value);
    return map['success'] == true && map.containsKey('data') ? map['data'] : value;
  }

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
      : <Map<String, dynamic>>[];

  Future<dynamic> _waitForSearch(dynamic initial) async {
    var response = initial;
    var data = _unwrap(response);
    var result = _map(data);
    final searchId = result['search_id']?.toString();
    if (searchId == null || searchId.isEmpty || result['status'] != 'running') {
      if (result['status'] == 'error') {
        throw ChorusApiException(
          (result['error'] ?? result['message'] ?? 'OSAP no pudo completar la búsqueda.').toString(),
        );
      }
      return response;
    }

    for (var attempt = 0; attempt < 120; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      response = await widget.api.get(
        '/api/v1/catalog/searches/${Uri.encodeComponent(searchId)}',
      );
      data = _unwrap(response);
      result = _map(data);
      final status = result['status'];
      if (status == 'done') return response;
      if (status == 'error') {
        throw ChorusApiException(
          (result['error'] ?? result['message'] ?? 'OSAP no pudo completar la búsqueda.').toString(),
        );
      }
      if (status != 'running') return response;
    }
    throw const ChorusApiException(
      'La búsqueda sigue en curso. Vuelve a intentarlo dentro de unos instantes.',
    );
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _results = [];
      _total = null;
    });
    try {
      final initial = await widget.api.post(
        '/api/v1/catalog/searches',
        {'query': query, 'limit': 20, 'page': 1},
      );
      final response = await _waitForSearch(initial);
      final data = _unwrap(response);
      final map = _map(data);
      final rawResults = data is List ? data : (map['results'] ?? map['items']);
      if (!mounted) return;
      setState(() {
        _results = _list(rawResults);
        _total = map['total'] is num ? (map['total'] as num).toInt() : _results.length;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _representations(Map<String, dynamic> item) {
    final values = _list(item['representations']);
    if (values.isNotEmpty) return values;
    final single = _map(item['representation']);
    return single.isEmpty ? [] : [single];
  }

  String _workTitle(Map<String, dynamic> work) =>
      (work['title'] ?? work['name'] ?? 'Obra sin título').toString();

  String _representationTitle(
    Map<String, dynamic> representation,
    Map<String, dynamic> work,
  ) {
    final metadata = _map(representation['metadata']);
    return (metadata['representation_title'] ??
            representation['title'] ??
            _workTitle(work))
        .toString();
  }

  Future<void> _showRepresentation(
    Map<String, dynamic> work,
    Map<String, dynamic> representation,
  ) async {
    final id = representation['id']?.toString();
    if (id == null || id.isEmpty) {
      _showDetail(work, representation, null);
      return;
    }
    try {
      final detail = await widget.api.get(
        '/api/v1/catalog/representations/${Uri.encodeComponent(id)}',
      );
      _showDetail(work, representation, _map(_unwrap(detail)));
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
    final metadata = _map(detail?['metadata']).isNotEmpty
        ? _map(detail?['metadata'])
        : _map(representation['metadata']);
    final format = (detail?['format'] ?? representation['format'] ?? 'No indicado').toString();
    final provider = (detail?['provider'] ?? representation['provider'] ?? 'OSAP').toString();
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
                _DetailLine(label: 'Compositor', value: work['composer']?.toString()),
                _DetailLine(label: 'Catálogo', value: work['catalogue']?.toString()),
                _DetailLine(label: 'Proveedor', value: provider),
                _DetailLine(label: 'Formato', value: format),
                _DetailLine(
                  label: 'Disponibilidad',
                  value: available == null ? 'No indicada' : (available == true ? 'Disponible' : 'No disponible'),
                ),
                _DetailLine(
                  label: 'Licencia',
                  value: (metadata['license'] ?? metadata['licence'])?.toString() ?? 'No indicada',
                ),
                _DetailLine(label: 'Instrumentación', value: metadata['instrumentation']?.toString()),
                _DetailLine(label: 'Voces', value: metadata['voicing']?.toString()),
                const SizedBox(height: 18),
                const Text(
                  'La ficha se consulta desde OSAP. La apertura del fichero en el visor móvil requiere que Chorus publique el endpoint binario autenticado; esa ruta todavía no forma parte del contrato del host.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                    ],
                  ),
                ),
                if (_loading) const LinearProgressIndicator(),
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
                if (!_loading && _error == null && _total != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('$_total resultados'),
                    ),
                  ),
                Expanded(
                  child: _results.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              _error != null
                                  ? 'No se han podido cargar los resultados.'
                                  : _total == null
                                      ? 'Introduce un criterio para consultar el catálogo.'
                                      : 'No se han encontrado obras.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = _results[index];
                            final work = _map(item['work']).isNotEmpty
                                ? _map(item['work'])
                                : item;
                            final representations = _representations(item);
                            final subtitle = [
                              work['composer'],
                              work['catalogue'],
                              representations.isEmpty
                                  ? 'Sin recursos asociados'
                                  : '${representations.length} recursos',
                            ].where((value) => value != null && value.toString().isNotEmpty).join(' · ');
                            return Card(
                              child: ExpansionTile(
                                leading: const CircleAvatar(child: Icon(Icons.library_music_outlined)),
                                title: Text(_workTitle(work), maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: subtitle.isEmpty ? null : Text(subtitle),
                                children: representations.isEmpty
                                    ? const [
                                        ListTile(title: Text('OSAP no ha devuelto recursos para esta obra.')),
                                      ]
                                    : representations.map((representation) {
                                        final metadata = _map(representation['metadata']);
                                        final detail = [
                                          representation['format'],
                                          representation['provider'],
                                          metadata['instrumentation'],
                                        ].where((value) => value != null && value.toString().isNotEmpty).join(' · ');
                                        return ListTile(
                                          contentPadding: const EdgeInsets.only(left: 28, right: 16),
                                          leading: const Icon(Icons.description_outlined),
                                          title: Text(_representationTitle(representation, work)),
                                          subtitle: detail.isEmpty ? null : Text(detail),
                                          trailing: const Icon(Icons.chevron_right),
                                          onTap: () => _showRepresentation(work, representation),
                                        );
                                      }).toList(),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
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
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Expanded(child: Text(value!)),
        ],
      ),
    );
  }
}
