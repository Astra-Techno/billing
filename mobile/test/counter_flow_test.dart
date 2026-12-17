import 'package:ai_billing/core/cart.dart';
import 'package:ai_billing/core/counter.dart';
import 'package:ai_billing/core/offline.dart';
import 'package:ai_billing/screens/pay_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'phase2_flow_test.dart' show Rig;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    HeldBills.reset();
  });

  test('quick cash offers the exact amount and round notes above it', () {
    expect(quickCash(400), [400, 500, 2000]);
    expect(quickCash(437), [437, 440, 450, 500]);
  });

  for (final (label, size, ratio) in const [
    ('392 dp phone', Size(1080, 2340), 2.75),
    ('small 360 dp phone', Size(720, 1520), 2.0),
  ]) {
    testWidgets('fix the bill, give a discount and change on a $label', (
      tester,
    ) async {
      final rig = Rig();
      await rig.start(tester, size: size, ratio: ratio);
      await rig.openNewBill(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pump();

      // Open the bill and change the rice's price.
      await tester.tap(find.byKey(const Key('open-bill')));
      await tester.pumpAndSettle();
      expect(find.text('Your bill'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Ponni rice 5 kg'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit-price')), '400');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('price changed'), findsOneWidget);

      // Add something that isn't in the list.
      await tester.tap(find.byKey(const Key('add-loose-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('loose-name')), 'Carry bag');
      await tester.enterText(find.byKey(const Key('loose-amount')), '10');
      await tester.tap(find.byKey(const Key('loose-add')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Carry bag'), findsOneWidget);

      // Take 10 off the bill.
      await tester.tap(find.byKey(const Key('bill-discount')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('discount-amount')), '10');
      await tester.tap(find.byKey(const Key('discount-save')));
      await tester.pumpAndSettle();
      expect(find.text('− ₹10'), findsOneWidget);
      expect(find.text('₹400'), findsWidgets);

      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();

      // Cash: 500 handed over, 100 to give back.
      await tester.ensureVisible(find.byKey(const Key('cash-key-00')));
      await tester.pumpAndSettle();
      for (final k in ['5', '0', '0']) {
        await tester.tap(find.byKey(Key('cash-key-$k')));
        await tester.pump();
      }
      expect(find.text('Give back ₹100'), findsOneWidget);
      await tester.tap(find.textContaining('Complete sale'));
      await tester.pumpAndSettle();

      final body = rig.server.checkouts.single;
      expect(body['discount_type'], 'amount');
      expect(body['discount_value'], inInclusiveRange(9, 10));
      final items = (body['items'] as List).cast<Map>();
      expect(items.length, 2);
      expect(items.last['product_id'], isNull);
      expect(items.last['description'], 'Carry bag');
      expect(items.first['unit_price'], closeTo(380.95, 0.01));

      expect(find.text('Sale complete'), findsOneWidget);
      expect(find.byKey(const Key('give-back')), findsOneWidget);
      expect(find.byKey(const Key('send-whatsapp')), findsOneWidget);
    });
  }

  testWidgets('hold a bill, serve the next, then go back to it', (
    tester,
  ) async {
    final rig = Rig();
    await rig.start(tester);
    await rig.openNewBill(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
    await tester.pump();
    await tester.tap(find.byKey(const Key('hold-bill')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('held-bills')), findsOneWidget);
    expect(find.text('Bill 1 · ₹420'), findsOneWidget);
    expect(find.text('Charge'), findsNothing);

    // The next customer buys oil.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add').last);
    await tester.pump();
    expect(find.text('Bill 2 · ₹210'), findsOneWidget);

    await tester.tap(find.text('Bill 1 · ₹420'));
    await tester.pumpAndSettle();
    expect(find.text('₹420'), findsWidgets);
    expect(find.text('1 item'), findsOneWidget);

    // Closing New bill keeps both; they are there when it opens again.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await rig.openNewBill(tester);
    expect(find.text('Bill 1 · ₹420'), findsOneWidget);
    expect(find.text('Bill 2 · ₹210'), findsOneWidget);
  });

  testWidgets('the items this phone sells most show first', (tester) async {
    final rig = Rig();
    rig.server.products.add({
      'id': 13,
      'name': 'Toor dal 1 kg',
      'price': 160,
      'gst_rate': 0,
      'price_includes_tax': 0,
      'unit': 'Nos',
      'active': 1,
    });
    await rig.start(tester);
    final cart = Cart();
    for (final p in rig.server.products) {
      cart.add(p);
    }
    await TopItems(rig.store).record(scopeOf(rig.session.api), cart);

    await rig.openNewBill(tester);
    expect(find.byKey(const Key('best-sellers')), findsOneWidget);
    expect(find.text('Sells most'), findsOneWidget);

    // A tile adds one; searching hides the tiles.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('best-sellers')),
        matching: find.text('Toor dal 1 kg'),
      ),
    );
    await tester.pump();
    expect(find.text('1 item'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'dal');
    await tester.pump();
    expect(find.byKey(const Key('best-sellers')), findsNothing);
  });

  testWidgets('owners see what is left to set up on Home', (tester) async {
    final rig = Rig();
    await rig.start(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('setup-checklist')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Get your shop ready'), findsOneWidget);
    // The fake shop has a UPI ID but no address and no printer.
    expect(find.text('Add shop address and phone'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide this list'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('setup-checklist')), findsNothing);
  });
}
