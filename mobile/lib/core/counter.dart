import 'cart.dart';
import 'local_store.dart';

/// Bills put on hold at the counter, so one customer can wait while the
/// next is served. They live while the app is open and are kept apart for
/// each shop. Closing the app drops them, like a paper bill left on the
/// counter overnight.
class HeldBills {
  HeldBills._();

  static final Map<String, List<BillTicket>> _byScope = {};
  static final Map<String, int> _lastNumber = {};

  /// The open bills for [scope], oldest first.
  static List<BillTicket> of(String scope) =>
      _byScope.putIfAbsent(scope, () => []);

  /// A new, empty bill with the next number.
  static BillTicket start(String scope) {
    final list = of(scope);
    final n = (_lastNumber[scope] ?? 0) + 1;
    _lastNumber[scope] = n;
    final ticket = BillTicket(n);
    list.add(ticket);
    return ticket;
  }

  /// Bills that still have items, other than [except].
  static List<BillTicket> waiting(String scope, {BillTicket? except}) =>
      of(scope).where((b) => b != except && !b.cart.isEmpty).toList();

  /// Drops bills with nothing on them; numbering restarts once all are gone.
  static void tidy(String scope, {BillTicket? keep}) {
    final list = of(scope);
    list.removeWhere((b) => b != keep && b.cart.isEmpty);
    if (list.isEmpty) _lastNumber[scope] = 0;
  }

  static void remove(String scope, BillTicket ticket) {
    of(scope).remove(ticket);
  }

  /// For tests.
  static void reset() {
    _byScope.clear();
    _lastNumber.clear();
  }
}

/// How many of each item this phone has sold, so the counter can show the
/// shop's own best sellers first. Kept on the phone for each shop.
class TopItems {
  TopItems(this.store);

  final LocalStore store;

  static String _key(String scope) =>
      'top_items_${scope.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}';

  Future<Map<int, double>> load(String scope) async {
    try {
      final raw = await store.read(_key(scope));
      if (raw is! Map) return {};
      final out = <int, double>{};
      raw.forEach((k, v) {
        final id = int.tryParse('$k');
        final n = v is num ? v.toDouble() : double.tryParse('$v');
        if (id != null && id > 0 && n != null && n > 0) out[id] = n;
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  /// Adds one sale's items. Counts a line once per sale, whatever the
  /// quantity, so one bulk sale doesn't push out everyday items.
  Future<Map<int, double>> record(String scope, Cart cart) async {
    final counts = await load(scope);
    for (final line in cart.lines) {
      if (line.loose || line.productId <= 0) continue;
      counts[line.productId] = (counts[line.productId] ?? 0) + 1;
    }
    // Keep the list small: the 40 most sold.
    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final kept = {for (final e in top.take(40)) '${e.key}': e.value};
    try {
      await store.write(_key(scope), kept);
    } catch (_) {}
    return {for (final e in top.take(40)) e.key: e.value};
  }

  /// The ids of the [limit] most sold items, most sold first.
  static List<int> best(Map<int, double> counts, {int limit = 6}) {
    final list = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(limit).map((e) => e.key).toList();
  }
}
