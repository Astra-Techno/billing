import 'api.dart';

/// Lists that rarely change (states, tax rates), read once per sign-in and
/// shared by every form.
class Reference {
  Reference._();

  static final _cache = <String, Future<List<Map<String, dynamic>>>>{};

  static Future<List<Map<String, dynamic>>> _once(
    String key,
    Future<List<Map<String, dynamic>>> Function() load,
  ) {
    final hit = _cache[key];
    if (hit != null) return hit;
    final f = load();
    _cache[key] = f;
    // A failed read is tried again next time instead of being remembered.
    f.catchError((_) {
      _cache.remove(key);
      return <Map<String, dynamic>>[];
    });
    return f;
  }

  /// Indian states and union territories, by name.
  static Future<List<Map<String, dynamic>>> states(ApiClient api) =>
      _once('states:${api.baseUrl}', () => api.all('IndianState'));

  /// The shop's GST rates.
  static Future<List<Map<String, dynamic>>> taxRates(ApiClient api) =>
      _once('tax:${api.baseUrl}:${api.businessId}', () => api.all('TaxRate'));

  /// Forgets everything, e.g. after the shop changes its tax rates.
  static void clear([String? prefix]) {
    if (prefix == null) {
      _cache.clear();
    } else {
      _cache.removeWhere((k, _) => k.startsWith(prefix));
    }
  }
}
