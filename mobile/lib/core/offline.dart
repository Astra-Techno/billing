import 'package:flutter/foundation.dart';

import 'api.dart';
import 'escpos.dart';
import 'format.dart';
import 'local_store.dart';

/// One quick bill (cash, UPI or card) made with no signal. It is sent later
/// to Invoice.checkout with the same pos_request_id, which the server uses
/// to ignore repeats, so a sale is never billed twice.
class QueuedBill {
  QueuedBill({
    required this.id,
    required this.scope,
    required this.body,
    required this.total,
    required this.customer,
    required this.lines,
    required this.createdAt,
    this.status = 'waiting',
    this.error,
  });

  /// The pos_request_id.
  final String id;

  /// Which server and shop it belongs to.
  final String scope;

  /// The exact checkout request, with the sale's own dates.
  final Map<String, dynamic> body;

  /// The phone's estimate; the server's figure is final.
  final double total;
  final String customer;

  /// name, qty, unit, amount for the paper receipt.
  final List<Map<String, dynamic>> lines;
  final DateTime createdAt;

  /// waiting, or failed when the server turned it down.
  String status;
  String? error;

  String get method => '${body['method'] ?? 'cash'}';
  bool get failed => status == 'failed';

  Map<String, dynamic> toJson() => {
    'id': id,
    'scope': scope,
    'body': body,
    'total': total,
    'customer': customer,
    'lines': lines,
    'created_at': createdAt.toIso8601String(),
    'status': status,
    'error': error,
  };

  factory QueuedBill.fromJson(Map<String, dynamic> j) => QueuedBill(
    id: '${j['id']}',
    scope: '${j['scope']}',
    body: Map<String, dynamic>.from(j['body'] as Map),
    total: toNum(j['total']),
    customer: '${j['customer'] ?? 'Walk-in customer'}',
    lines: (j['lines'] is List ? j['lines'] as List : const [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList(),
    createdAt: DateTime.tryParse('${j['created_at']}') ?? DateTime.now(),
    status: '${j['status'] ?? 'waiting'}',
    error: j['error']?.toString(),
  );
}

class SyncResult {
  const SyncResult({this.sent = 0, this.failed = 0, this.offline = false});

  final int sent;
  final int failed;

  /// True when the connection dropped and some bills are still waiting.
  final bool offline;
}

/// "server|shop" so saved data never crosses shops or servers.
String scopeOf(ApiClient api) => '${api.baseUrl}|${api.businessId}';

/// Sales saved on the phone while offline, waiting to be sent.
class OfflineQueue extends ChangeNotifier {
  OfflineQueue(this.store);

  final LocalStore store;
  static const _key = 'queued_bills';

  final List<QueuedBill> _all = [];
  String scope = '';
  bool _loaded = false;
  bool _syncing = false;

  bool get syncing => _syncing;

  /// Bills for the shop that is open now, oldest first.
  List<QueuedBill> get bills =>
      _all.where((b) => b.scope == scope).toList(growable: false);

  int get waitingCount => bills.where((b) => !b.failed).length;
  double get total => bills.fold(0, (s, b) => s + b.total);

  Future<void> load() async {
    if (_loaded) return;
    final raw = await store.read(_key);
    _all
      ..clear()
      ..addAll(
        (raw is List ? raw : const []).whereType<Map>().map(
          (m) => QueuedBill.fromJson(Map<String, dynamic>.from(m)),
        ),
      );
    _loaded = true;
    notifyListeners();
  }

  void useScope(String value) {
    if (scope == value) return;
    scope = value;
    notifyListeners();
  }

  Future<void> _save() =>
      store.write(_key, _all.map((b) => b.toJson()).toList());

  Future<void> add(QueuedBill bill) async {
    await load();
    if (_all.any((b) => b.id == bill.id)) return;
    _all.add(bill);
    await _save();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    _all.removeWhere((b) => b.id == id);
    await _save();
    notifyListeners();
  }

  /// Sends waiting bills in the order they were made. Stops at the first
  /// network failure. A bill the server turns down (for example an item that
  /// was deleted) is kept and marked, so the owner can see why.
  /// [retryFailed] also tries the bills the server turned down before.
  Future<SyncResult> sync(ApiClient api, {bool retryFailed = false}) async {
    await load();
    if (_syncing || api.token == null || api.businessId == null) {
      return const SyncResult();
    }
    useScope(scopeOf(api));
    _syncing = true;
    notifyListeners();
    var sent = 0;
    var failed = 0;
    var offline = false;
    try {
      for (final bill in bills) {
        if (bill.failed && !retryFailed) continue;
        try {
          await api.task('Invoice', 'checkout', bill.body);
          _all.removeWhere((b) => b.id == bill.id);
          sent++;
        } on ApiException catch (e) {
          if (e.isNetwork || e.isUnauthorized || (e.status ?? 0) >= 500) {
            // Try again later; the server may be down or we were signed out.
            offline = true;
            break;
          }
          bill
            ..status = 'failed'
            ..error = e.message;
          failed++;
        }
        await _save();
        notifyListeners();
      }
    } finally {
      _syncing = false;
      await _save();
      notifyListeners();
    }
    return SyncResult(sent: sent, failed: failed, offline: offline);
  }
}

/// Items, location and shop details saved for billing with no signal.
class OfflineCache {
  OfflineCache(this.store);

  final LocalStore store;

  static const _productKeys = [
    'id',
    'name',
    'price',
    'gst_rate',
    'price_includes_tax',
    'unit',
    'discount_value',
    'discount_type',
    'sku',
    'barcode',
    'pos_category',
    'active',
    'track_stock',
    'available_stock',
  ];

  String _k(String what, String scope) => '${what}_${scope.hashCode}';

  /// Saves the items. [cursor] is the server time of the last sync and
  /// [fullAt] when the whole list was last fetched (see syncCatalogue).
  Future<void> saveCatalogue(
    String scope,
    List<Map<String, dynamic>> products,
    int? locationId, {
    String? cursor,
    DateTime? fullAt,
  }) => store.write(_k('catalogue', scope), {
    'scope': scope,
    'saved_at': DateTime.now().toIso8601String(),
    'location_id': locationId,
    'cursor': ?cursor,
    'full_at': ?fullAt?.toIso8601String(),
    'products': [
      for (final p in products)
        {
          for (final k in _productKeys)
            if (p[k] != null) k: p[k],
        },
    ],
  });

  Future<
    ({
      List<Map<String, dynamic>> products,
      int? locationId,
      DateTime savedAt,
      String? cursor,
      DateTime? fullAt,
    })?
  >
  loadCatalogue(String scope) async {
    final raw = await store.read(_k('catalogue', scope));
    if (raw is! Map || raw['scope'] != scope) return null;
    return (
      products: (raw['products'] is List ? raw['products'] as List : const [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList(),
      locationId: int.tryParse('${raw['location_id'] ?? ''}'),
      savedAt: DateTime.tryParse('${raw['saved_at']}') ?? DateTime.now(),
      cursor: raw['cursor'] as String?,
      fullAt: DateTime.tryParse('${raw['full_at'] ?? ''}'),
    );
  }

  Future<void> saveShop(String scope, {String? name, String? upiId}) =>
      store.write(_k('shop', scope), {
        'scope': scope,
        'name': name,
        'upi_id': upiId,
      });

  Future<({String? name, String? upiId})?> loadShop(String scope) async {
    final raw = await store.read(_k('shop', scope));
    if (raw is! Map || raw['scope'] != scope) return null;
    return (name: raw['name'] as String?, upiId: raw['upi_id'] as String?);
  }

  Future<void> forget(String scope) async {
    await store.delete(_k('catalogue', scope));
    await store.delete(_k('shop', scope));
  }
}

/// The paper slip for a sale saved offline. It says plainly that the bill
/// number comes later and that the total is the phone's estimate.
Uint8List pendingReceipt(
  QueuedBill bill, {
  String shopName = '',
  String? upiId,
}) {
  final p = EscPos()
    ..line(shopName.isEmpty ? 'AI Billing' : shopName, bold: true, align: 1)
    ..line(EscPos.rule)
    ..line('RECEIPT', bold: true, align: 1)
    ..line('Bill no: pending (sent when online)')
    ..line('Date: ${bill.body['issue_date'] ?? ymd(bill.createdAt)}')
    ..line('Bill to: ${bill.customer}')
    ..line(EscPos.rule);
  for (final l in bill.lines) {
    final qty = toNum(l['qty']);
    p
      ..line('${l['name']}', bold: true)
      ..pair(
        '${qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty} ${l['unit'] ?? 'Nos'}',
        paperMoney(toNum(l['amount'])),
      );
  }
  // A discount on the whole bill is the gap between the lines and the total.
  if (bill.body['discount_type'] == 'amount' &&
      toNum(bill.body['discount_value']) > 0) {
    final lines = bill.lines.fold<double>(0, (s, l) => s + toNum(l['amount']));
    final off = (lines - bill.total).roundToDouble();
    if (off > 0) p.pair('Discount', '-${paperMoney(off)}');
  }
  p
    ..line(EscPos.rule)
    ..pair('TOTAL', paperMoney(bill.total), bold: true)
    ..line('Paid by ${bill.method.toUpperCase()}')
    ..line('GST as per final bill.');
  if (upiId != null && upiId.isNotEmpty) p.line('UPI: $upiId');
  p
    ..line('Thank you!', bold: true, align: 1)
    ..line(' ');
  return p.done();
}
