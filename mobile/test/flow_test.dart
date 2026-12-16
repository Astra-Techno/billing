import 'dart:convert';

import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/session.dart';
import 'package:ai_billing/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A pretend billing server that answers like the real API.
class FakeServer {
  final calls = <http.Request>[];
  Map<String, dynamic>? checkoutBody;

  http.Response _ok(Object data, {int? total}) => http.Response(
    jsonEncode({'success': true, 'data': data, 'total': ?total}),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request req) async {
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
      case 'list/Invoice':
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
          {
            'id': 11,
            'name': 'Ponni rice 5 kg',
            'price': 420,
            'gst_rate': 5,
            'price_includes_tax': 1,
            'unit': 'Bag',
          },
          {
            'id': 12,
            'name': 'Groundnut oil 1 L',
            'price': 210,
            'gst_rate': 5,
            'price_includes_tax': 1,
            'unit': 'Nos',
          },
        ]);
      case 'task/Inventory/overview':
        return _ok({
          'defaultId': 3,
          'locations': [
            {'id': 3},
          ],
        });
      case 'item/Business':
        return _ok({'name': 'Sri Murugan Stores', 'upi_id': 'murugan@okbank'});
      case 'task/Invoice/checkout':
        checkoutBody = jsonDecode(req.body) as Map<String, dynamic>;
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final (label, size, ratio) in const [
    ('392 dp phone', Size(1080, 2340), 2.75),
    ('small 360 dp phone', Size(720, 1520), 2.0),
  ]) {
    testWidgets('sign in, see today, ring up a sale on a $label', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      final server = FakeServer();
      final session = Session(
        api: ApiClient(
          baseUrl: 'https://shop.test/api',
          httpClient: MockClient(server.handle),
        ),
      );
      await session.restore();
      session.api.baseUrl = 'https://shop.test/api';
      await tester.pumpWidget(BillingApp(session: session));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to AI Billing'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'owner@shop.test',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'secret',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      // Home: greeting, today's paid sales (draft left out), what is due.
      expect(find.textContaining('Mathavan'), findsOneWidget);
      expect(find.text('₹1,200'), findsOneWidget);
      expect(find.text('₹42,300 to collect'), findsOneWidget);
      // Recent bills sit below the fold on small phones.
      await tester.scrollUntilVisible(
        find.text('Anbu Stationery'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Anbu Stationery'), findsOneWidget);
      final login = server.calls.firstWhere(
        (r) => r.url.path.endsWith('/login'),
      );
      expect(login.method, 'POST');
      final later = server.calls.last;
      expect(later.headers['Authorization'], 'Bearer tok');
      expect(later.headers['X-Business-ID'], '5');

      // New bill: two rice, one oil.
      await tester.tap(find.byKey(const Key('nav-new-bill')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pump();
      await tester.tap(find.byTooltip('One more').first);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pump();
      expect(find.text('₹1,050'), findsOneWidget);

      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UPI'));
      await tester.pumpAndSettle();
      expect(find.text('murugan@okbank'), findsOneWidget);
      await tester.tap(find.textContaining('Complete sale'));
      await tester.pumpAndSettle();

      expect(find.text('Sale complete'), findsOneWidget);
      expect(find.textContaining('INV-0412'), findsOneWidget);
      final body = server.checkoutBody!;
      expect(body['method'], 'upi');
      expect(body['location_id'], 3);
      expect(body['invoice_type'], 'retail');
      expect((body['pos_request_id'] as String).length, 36);
      final items = (body['items'] as List).cast<Map<String, dynamic>>();
      expect(items.map((i) => i['quantity']), [2, 1]);
      expect(items.first['unit_price'], 400);

      // Next bill goes back to an empty bill.
      await tester.tap(find.text('Next bill'));
      await tester.pumpAndSettle();
      expect(find.text('New bill'), findsOneWidget);
      expect(find.text('Charge'), findsNothing);
    });
  }
}
