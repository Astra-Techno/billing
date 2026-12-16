import 'api.dart';

/// What a catalogue sync brought back.
class CatalogueSync {
  CatalogueSync({
    required this.products,
    required this.cursor,
    required this.full,
    required this.changed,
  });

  /// Every active item, in the server's order (by name).
  final List<Map<String, dynamic>> products;

  /// The server's time when this sync started; send it as `filter.since`
  /// next time. Null when the server has no `Product:changes`.
  final String? cursor;

  /// True when the whole list was fetched, false when only changes were.
  final bool full;

  /// How many items came back from the server.
  final int changed;
}

const _pageSize = 500;
const _maxPages = 200;

bool _isActive(Map<String, dynamic> p) => '${p['active'] ?? 1}' != '0';

List<Map<String, dynamic>> _sorted(Iterable<Map<String, dynamic>> items) =>
    items.toList()..sort(
      (a, b) => '${a['name'] ?? ''}'.toLowerCase().compareTo(
        '${b['name'] ?? ''}'.toLowerCase(),
      ),
    );

/// Brings the phone's item list up to date.
///
/// With [cached] items and the [since] cursor from the last sync, only the
/// items changed since then are fetched and merged in (switched-off items
/// are dropped). Without them, every item is fetched, in pages of 500. On a
/// server that predates `Product:changes` it falls back to `all/Product`.
Future<CatalogueSync> syncCatalogue(
  ApiClient api, {
  List<Map<String, dynamic>>? cached,
  String? since,
}) async {
  final incremental = cached != null && since != null && since.isNotEmpty;
  final rows = <Map<String, dynamic>>[];
  String? serverTime;
  try {
    for (var page = 1; page <= _maxPages; page++) {
      final res = await api.list('Product:changes', {
        'limit': _pageSize,
        'page': page,
        if (incremental) 'filter.since': since,
      });
      if (page == 1 && res.rows.isNotEmpty) {
        final t = '${res.rows.first['server_time'] ?? ''}';
        if (t.isNotEmpty) serverTime = t;
      }
      rows.addAll(res.rows);
      if (res.rows.length < _pageSize || rows.length >= res.total) break;
    }
  } on ApiException catch (e) {
    if (e.status != 403 && e.status != 404) rethrow;
    final all = await api.all('Product');
    return CatalogueSync(
      products: all.where(_isActive).toList(),
      cursor: null,
      full: true,
      changed: all.length,
    );
  }

  if (!incremental) {
    return CatalogueSync(
      products: rows.where(_isActive).toList(),
      cursor: serverTime,
      full: true,
      changed: rows.length,
    );
  }

  final byId = <String, Map<String, dynamic>>{
    for (final p in cached) '${p['id']}': p,
  };
  for (final r in rows) {
    final id = '${r['id']}';
    if (_isActive(r)) {
      byId[id] = r;
    } else {
      byId.remove(id);
    }
  }
  return CatalogueSync(
    products: _sorted(byId.values),
    // Nothing changed: keep the old cursor, the window is still empty.
    cursor: serverTime ?? since,
    full: false,
    changed: rows.length,
  );
}
