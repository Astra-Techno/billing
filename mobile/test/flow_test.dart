import 'package:ai_billing/core/counter.dart';
import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/local_store.dart';
import 'package:ai_billing/core/session.dart';
import 'package:ai_billing/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    HeldBills.reset();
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
        store: MemoryStore(),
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
      // The slim shop read, so bank details never reach the phone.
      expect(
        server.calls.map((r) => r.url.path),
        isNot(contains('/api/item/Business')),
      );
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
