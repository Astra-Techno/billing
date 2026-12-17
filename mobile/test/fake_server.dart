import 'dart:convert';

import 'package:http/http.dart' as http;

/// A pretend billing server that answers like the real API.
class FakeServer {
  final calls = <http.Request>[];
  Map<String, dynamic>? checkoutBody;
  final checkouts = <Map<String, dynamic>>[];

  /// When true every call fails as if the phone had no signal.
  bool offline = false;

  /// When true the server predates the slim shop read, signed-in devices and
  /// Dashboard:today (answers 404/403 to them).
  bool oldServer = false;

  /// Items in the shop. all/Product sends the active ones.
  final products = <Map<String, dynamic>>[
    {
      'id': 11,
      'name': 'Ponni rice 5 kg',
      'barcode': '8901234567890',
      'price': 420,
      'gst_rate': 5,
      'price_includes_tax': 1,
      'unit': 'Bag',
      'active': 1,
    },
    {
      'id': 12,
      'name': 'Groundnut oil 1 L',
      'price': 210,
      'gst_rate': 5,
      'price_includes_tax': 1,
      'unit': 'Nos',
      'active': 1,
    },
  ];

  /// What list/Product:changes answers when asked with filter.since.
  final changedSince = <Map<String, dynamic>>[];

  /// The filter.since of each list/Product:changes call (null = full).
  final sinces = <String?>[];

  String serverTime = '2026-12-16 10:00:00';

  /// The cashier's open phone shift, as task/CashierShift/current sends it.
  Map<String, dynamic>? openShift;

  /// Sign-ins listed by task/Auth/sessions; endSession removes one.
  final sessions = <Map<String, dynamic>>[
    {
      'id': 3,
      'name': 'Samsung SM-A155F',
      'current': true,
      'last_used_at': '2026-12-16 10:00:00',
      'created_at': '2026-12-01 09:00:00',
    },
    {
      'id': 2,
      'name': 'Redmi Note 13',
      'current': false,
      'last_used_at': '2026-11-20 18:30:00',
      'created_at': '2026-11-02 09:00:00',
    },
    {
      'id': 1,
      'name': 'web',
      'current': false,
      'last_used_at': null,
      'created_at': '2026-10-01 09:00:00',
    },
  ];

  http.Response _ok(Object data, {int? total}) => http.Response(
    jsonEncode({'success': true, 'data': data, 'total': ?total}),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  http.Response _notFound() => http.Response(
    jsonEncode({'success': false, 'message': 'Not found.'}),
    404,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request req) async {
    if (offline) throw http.ClientException('no signal');
    calls.add(req);
    final path = req.url.path.replaceFirst('/api/', '');
    switch (path) {
      case 'login':
        return _ok({
          'token': 'tok',
          'user': {'id': 1, 'name': 'Mathavan K'},
          'businesses': [
            {'id': 5, 'name': 'Sri Murugan Stores', 'role': 'owner'},
          ],
          'business_id': 5,
        });
      case 'list/Dashboard:stats':
        return _ok([
          {
            'total_outstanding': 42300,
            'overdue_count': 3,
            'total_paid_month': 210000,
          },
        ]);
      case 'list/Dashboard:today':
        if (oldServer) {
          return http.Response(
            jsonEncode({'success': false, 'message': 'No access.'}),
            403,
          );
        }
        return _ok([
          {
            'bill_count': 1,
            'total_sales': '1200.00',
            'total_collected': '1200.00',
          },
        ], total: 1);
      case 'list/Invoice':
        if (req.url.queryParameters['filter.unpaid'] == '1') {
          return _ok([
            {
              'id': 21,
              'number': 'INV-0021',
              'total': 500,
              'amount_due': 500,
              'status': 'sent',
              'client_name': 'Kumar Traders',
              'issue_date': '2026-12-10',
            },
            {
              'id': 22,
              'number': 'INV-0022',
              'total': 900,
              'amount_due': 400,
              'status': 'partial',
              'client_name': 'Lakshmi Bakery',
              'issue_date': '2026-12-09',
            },
          ], total: 2);
        }
        if (req.url.queryParameters['filter.from_date'] != null) {
          return _ok([
            {'id': 1, 'total': 1200, 'status': 'paid'},
            {'id': 2, 'total': 300, 'status': 'draft'},
          ], total: 2);
        }
        return _ok([
          {
            'id': 9,
            'number': 'INV-0411',
            'client_name': 'Anbu Stationery',
            'total': 12980,
            'amount_due': 12980,
            'status': 'sent',
            'issue_date': '2026-12-15',
          },
        ], total: 1);
      case 'all/Product':
        return _ok([
          for (final p in products)
            if (p['active'] != 0) p,
        ]);
      case 'list/Product:changes':
        if (oldServer) return _notFound();
        final since = req.url.queryParameters['filter.since'];
        sinces.add(since);
        final rows = since == null ? products : changedSince;
        final limit =
            int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 50;
        final page = int.tryParse(req.url.queryParameters['page'] ?? '') ?? 1;
        return _ok([
          for (final p in rows.skip((page - 1) * limit).take(limit))
            {...p, 'server_time': serverTime},
        ], total: rows.length);
      case 'task/Inventory/overview':
        return _ok({
          'defaultId': 3,
          'locations': [
            {'id': 3},
          ],
        });
      case 'item/Business:counter':
        if (oldServer) return _notFound();
        return _ok({'name': 'Sri Murugan Stores', 'upi_id': 'murugan@okbank'});
      case 'item/Business':
        return _ok({
          'name': 'Sri Murugan Stores',
          'upi_id': 'murugan@okbank',
          'bank_account_no': '000111222333',
        });
      case 'invoice/77/serial-data':
        return _ok({
          'bytes': base64Encode([0x1B, 0x40, 0x48, 0x69, 0x0A]),
        });
      case 'task/CashierShift/current':
        if (oldServer) return _ok({'required': false, 'shift': null});
        return _ok({'required': false, 'phone': true, 'shift': openShift});
      case 'task/CashierShift/open':
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        openShift ??= {
          'id': 41,
          'source': 'phone',
          // Today at 9:30, so the screen shows a time and not a date.
          'opened_at': '${_today()} 09:30:00',
          'opening_cash': b['opening_cash'],
          'invoice_count': 0,
          'cash_sales': 0,
          'upi_sales': 0,
          'card_sales': 0,
          'other_sales': 0,
          'expected_cash': b['opening_cash'],
        };
        return _ok({'required': false, 'phone': true, 'shift': openShift});
      case 'task/CashierShift/close':
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        final s = openShift;
        if (s == null) return _notFound();
        openShift = null;
        final counted = (b['counted_cash'] as num).toDouble();
        final expected = (s['expected_cash'] as num).toDouble();
        return _ok({
          'shift': {
            ...s,
            'status': 'closed',
            'counted_cash': counted,
            'cash_variance': counted - expected,
          },
        });
      case 'task/Auth/sessions':
        if (oldServer) return _notFound();
        return _ok(sessions);
      case 'task/Auth/endSession':
        final id = (jsonDecode(req.body) as Map<String, dynamic>)['id'];
        final before = sessions.length;
        sessions.removeWhere((s) => s['id'] == id && s['current'] != true);
        if (sessions.length == before) return _notFound();
        return _ok(const <String, dynamic>{});
      case 'task/Invoice/checkout':
        checkoutBody = jsonDecode(req.body) as Map<String, dynamic>;
        checkouts.add(checkoutBody!);
        final s = openShift;
        if (s != null && checkoutBody!['shift_id'] == s['id']) {
          s['invoice_count'] = (s['invoice_count'] as num) + 1;
          if (checkoutBody!['method'] == 'cash') {
            s['cash_sales'] = (s['cash_sales'] as num) + 630;
            s['expected_cash'] = (s['expected_cash'] as num) + 630;
          }
        }
        return _ok({
          'invoice_id': 77,
          'number': 'INV-0412',
          'total': 630,
          'status': 'paid',
        });
    }
    return http.Response(
      jsonEncode({'success': false, 'message': 'Not found: $path'}),
      404,
    );
  }
}

/// Today as yyyy-mm-dd on this computer's clock.
String _today() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}
