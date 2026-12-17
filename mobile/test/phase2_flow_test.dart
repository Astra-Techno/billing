import 'package:ai_billing/core/counter.dart';

import 'dart:convert';

import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/local_store.dart';
import 'package:ai_billing/core/session.dart';
import 'package:ai_billing/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';
import 'fakes.dart';

class Rig {
  Rig({this.withPrinter = false, List<String> scans = const []})
    : scanner = FakeScanner(scans);

  final server = FakeServer();
  final store = MemoryStore();
  final port = FakePrinterPort();
  final FakeScanner scanner;
  final bool withPrinter;
  late Session session;

  Future<void> start(WidgetTester tester, {Size? size, double? ratio}) async {
    tester.view.physicalSize = size ?? const Size(1080, 2340);
    tester.view.devicePixelRatio = ratio ?? 2.75;
    addTearDown(tester.view.reset);
    if (withPrinter) {
      await store.write('printer', {
        'name': 'PSF588',
        'address': '66:22:B3:01:02:03',
        'auto_print': false,
      });
    }
    session = Session(
      api: ApiClient(
        baseUrl: 'https://shop.test/api',
        httpClient: MockClient(server.handle),
      ),
      store: store,
      printerPort: port,
      scanner: scanner,
    );
    await session.restore();
    await tester.pumpWidget(BillingApp(session: session));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'owner@shop.test',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'pw');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
  }

  Future<void> openNewBill(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav-new-bill')));
    await tester.pumpAndSettle();
  }
}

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
    testWidgets('a sale with no internet is kept, printed and sent later '
        'on a $label', (tester) async {
      final rig = Rig(withPrinter: true);
      await rig.start(tester, size: size, ratio: ratio);

      // Open New bill once online, so the items are saved on the phone.
      await rig.openNewBill(tester);
      expect(find.text('Ponni rice 5 kg'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // The signal drops.
      rig.server.offline = true;
      await rig.openNewBill(tester);
      expect(
        find.textContaining('No internet. Showing items saved'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pump();
      await tester.tap(find.byTooltip('One more').first);
      await tester.pump();
      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Complete sale'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No internet right now'), findsOneWidget);

      await tester.tap(find.byKey(const Key('save-offline')));
      await tester.pumpAndSettle();
      expect(find.text('Sale saved on phone'), findsOneWidget);
      expect(find.textContaining('Bill number pending'), findsOneWidget);
      expect(find.text('Share'), findsNothing);

      // A paper receipt prints without the server.
      await tester.tap(find.byKey(const Key('print-bill')));
      await tester.pumpAndSettle();
      final paper = latin1.decode(rig.port.sent.single.$2);
      expect(paper, contains('pending'));
      expect(paper, contains('Rs 840'));

      final queued = rig.session.offline.bills.single;
      expect(queued.body['issue_date'], isNotNull);

      // Done goes back to Home, which shows the waiting sale.
      await tester.pump(const Duration(seconds: 5)); // let the note go
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('1 sale on this phone'), findsOneWidget);
      expect(find.text('₹840 waiting for internet'), findsOneWidget);

      // The signal is back: Send now sends it once, with the same id.
      rig.server.offline = false;
      await tester.tap(find.text('Send now'));
      await tester.pumpAndSettle();
      expect(rig.server.checkouts.length, 1);
      expect(rig.server.checkouts.single['pos_request_id'], queued.id);
      expect(rig.server.checkouts.single['method'], 'cash');
      expect(find.byKey(const Key('waiting-sales')), findsNothing);
      expect(find.text('1 sale sent'), findsOneWidget);
      expect(rig.session.offline.bills, isEmpty);
    });
  }

  testWidgets('scanning adds items, and says when a code is unknown', (
    tester,
  ) async {
    final rig = Rig(scans: ['8901234567890', '8901234567890', '4000000000006']);
    await rig.start(tester);
    await rig.openNewBill(tester);
    await tester.tap(find.byKey(const Key('scan-barcode')));
    await tester.pumpAndSettle();
    final outcomes = rig.scanner.outcomes;
    expect(outcomes.map((o) => o.added), [true, true, false]);
    expect(outcomes[0].message, 'Ponni rice 5 kg added');
    expect(outcomes[1].message, 'Ponni rice 5 kg added (2 in bill)');
    expect(outcomes[2].message, contains('No item has barcode 4000000000006'));
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('₹840'), findsOneWidget);
  });

  testWidgets('pick a printer, print a test page, then print a sale', (
    tester,
  ) async {
    final rig = Rig();
    await rig.start(tester);

    // More > Bluetooth printer.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Not set up yet'), findsOneWidget);
    await tester.tap(find.text('Bluetooth printer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PSF588'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Print a test page'));
    await tester.pumpAndSettle();
    expect(rig.port.sent.single.$1, '66:22:B3:01:02:03');
    expect(
      latin1.decode(rig.port.sent.single.$2),
      contains('Printer is ready'),
    );
    await tester.tap(find.text('Print every sale'));
    await tester.pumpAndSettle();
    expect(rig.session.printer.autoPrint, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('PSF588'), findsOneWidget);

    // A cash sale prints by itself, with the server's receipt bytes.
    await rig.openNewBill(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
    await tester.pump();
    await tester.tap(find.text('Charge'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sale complete'), findsOneWidget);
    expect(rig.port.sent.length, 2);
    expect(rig.port.sent.last.$2, [0x1B, 0x40, 0x48, 0x69, 0x0A]);
    expect(find.text('Sent to PSF588'), findsOneWidget);
  });

  testWidgets('an older server without the slim shop read still shows UPI', (
    tester,
  ) async {
    final rig = Rig();
    rig.server.oldServer = true;
    await rig.start(tester);
    await rig.openNewBill(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
    await tester.pump();
    await tester.tap(find.text('Charge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UPI'));
    await tester.pumpAndSettle();
    expect(find.text('murugan@okbank'), findsOneWidget);
  });

  testWidgets('sign-in sends the phone name; sign out another device', (
    tester,
  ) async {
    const channel = MethodChannel('ai_billing/device');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'name' ? 'Samsung SM-A155F' : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final rig = Rig();
    await rig.start(tester);
    final login = rig.server.calls.firstWhere(
      (r) => r.url.path == '/api/login',
    );
    expect(jsonDecode(login.body)['device_name'], 'Samsung SM-A155F');

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Signed-in devices'), 200);
    await tester.ensureVisible(find.text('Signed-in devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Signed-in devices'));
    await tester.pumpAndSettle();
    expect(find.text('This phone'), findsOneWidget);
    expect(find.text('Redmi Note 13'), findsOneWidget);
    expect(find.text('Web browser'), findsOneWidget);
    expect(find.textContaining('Used 1 Oct'), findsOneWidget);
    // The phone in hand has no Sign out button, the other two do.
    expect(find.widgetWithText(TextButton, 'Sign out'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(TextButton, 'Sign out').first);
    await tester.pumpAndSettle();
    expect(find.text('Sign out Redmi Note 13?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Redmi Note 13'), findsNothing);
    expect(rig.server.sessions.map((s) => s['id']), [3, 1]);
    final end = rig.server.calls.lastWhere(
      (r) => r.url.path == '/api/task/Auth/endSession',
    );
    expect(jsonDecode(end.body), {'id': 2});
  });

  testWidgets('to collect opens every unpaid bill in one list', (tester) async {
    final rig = Rig();
    await rig.start(tester);
    expect(find.text('₹1,200'), findsOneWidget);
    expect(
      rig.server.calls.any(
        (r) => r.url.queryParameters['filter.from_date'] != null,
      ),
      isFalse,
      reason: "today's sales come from Dashboard:today",
    );
    await tester.tap(find.text('₹42,300 to collect'));
    await tester.pumpAndSettle();
    expect(find.text('Kumar Traders'), findsOneWidget);
    expect(find.text('Lakshmi Bakery'), findsOneWidget);
    final q = rig.server.calls.last.url.queryParameters;
    expect(q['filter.unpaid'], '1');
    expect(q.containsKey('filter.status'), isFalse);
  });

  testWidgets('an older server still gets today and the Unpaid filter', (
    tester,
  ) async {
    final rig = Rig();
    rig.server.oldServer = true;
    await rig.start(tester);
    expect(find.text('₹1,200'), findsOneWidget);
    await tester.tap(find.text('₹42,300 to collect'));
    await tester.pumpAndSettle();
    final q = rig.server.calls.last.url.queryParameters;
    expect(q['filter.status'], 'sent');
    expect(q.containsKey('filter.unpaid'), isFalse);
  });

  testWidgets('open a shift, sell in it, close it with the cash counted', (
    tester,
  ) async {
    final rig = Rig();
    await rig.start(tester);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Not open'), findsOneWidget);
    await tester.tap(find.text('Cashier shift'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Cash in drawer now'),
      '500',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Open shift'));
    await tester.pumpAndSettle();
    expect(find.text('Open since 9:30 AM'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open since 9:30 AM'), findsOneWidget);

    // A cash sale carries the shift.
    await rig.openNewBill(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
    await tester.pump();
    await tester.tap(find.text('Charge'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Complete sale'));
    await tester.pumpAndSettle();
    expect(rig.server.checkoutBody!['shift_id'], 41);
    // Let the floating "sent" message go before tapping Done.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cashier shift'));
    await tester.pumpAndSettle();
    expect(find.text('₹1,130'), findsOneWidget); // 500 + 630 expected
    await tester.enterText(
      find.widgetWithText(TextField, 'Cash counted in drawer'),
      '1120',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Close shift'));
    await tester.pumpAndSettle();
    expect(find.text('Close this shift?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Close shift').last);
    await tester.pumpAndSettle();
    expect(find.text('Shift closed'), findsOneWidget);
    expect(find.text('Short by ₹10'), findsOneWidget);
    expect(rig.session.shift.isOpen, isFalse);
  });

  testWidgets('an older server hides the shift tile', (tester) async {
    final rig = Rig();
    rig.server.oldServer = true;
    await rig.start(tester);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Cashier shift'), findsNothing);
  });
}
