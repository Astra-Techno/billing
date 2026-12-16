import 'package:ai_billing/screens/office/purchase_orders.dart';
import 'package:ai_billing/screens/office/purchase_returns.dart';
import 'package:ai_billing/screens/office/purchases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';

Map<String, dynamic> purchase({String status = 'draft', num due = 840}) => {
  'id': 9,
  'number': 'PUR-0009',
  'status': status,
  'supplier_id': 21,
  'supplier_name': 'Sri Murugan Rice Mill',
  'supplier_mobile': '9443012345',
  'supplier_inv_no': 'SM/118',
  'invoice_date': '2026-12-12',
  'due_date': '2026-12-26',
  'place_of_supply': 33,
  'location_id': 1,
  'location_name': 'Main shop',
  'reverse_charge': 0,
  'subtotal': 800,
  'tax_total': 40,
  'total': 840,
  'amount_paid': 840 - due,
  'amount_due': due,
  'notes': '',
};

final riceIn = {
  'product_id': 11,
  'description': 'Ponni rice 5 kg',
  'hsn_sac': '1006',
  'unit': 'Bag',
  'quantity': 2,
  'unit_price': 400,
  'gst_rate': 5,
  'discount_pct': 0,
  'batch_no': 'B-77',
  'expiry_date': '2027-06-30',
  'total': 840,
};

OfficeServer purchaseServer({String status = 'draft', num due = 840}) {
  var current = status;
  var owed = due;
  return OfficeServer()
    ..on('item/PurchaseInvoice', (_) => purchase(status: current, due: owed))
    ..on('list/PurchaseInvoice:items', (_) => [riceIn])
    ..on('list/PurchaseInvoice:payments', (_) => [])
    ..on('task/PurchaseInvoice/record', (_) {
      current = 'recorded';
      return null;
    })
    ..on('task/PurchaseInvoice/pay', (c) {
      owed -= c.body['amount'] as num;
      current = owed > 0 ? 'partial' : 'paid';
      return {'amount_due': owed};
    });
}

/// A page with one button that opens [screen], so a form can close itself.
Widget opener(Widget screen) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => screen)),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  testWidgets('purchase bills list filters by status', (tester) async {
    final server = OfficeServer()
      ..on(
        'list/PurchaseInvoice',
        (c) => [
          if (c.query['filter.status'] != 'paid')
            {
              'id': 9,
              'number': 'PUR-0009',
              'status': 'recorded',
              'supplier_name': 'Sri Murugan Rice Mill',
              'invoice_date': '2026-12-12',
              'total': 840,
            },
        ],
      );
    await pumpOffice(tester, const PurchasesScreen(), server: server);
    expect(find.text('PUR-0009'), findsOneWidget);
    expect(find.text('Unpaid'), findsWidgets);

    await tester.dragUntilVisible(
      find.byKey(const Key('doc-filter-paid')),
      find.byKey(const Key('doc-filter-draft')),
      const Offset(-120, 0),
    );
    await tester.tap(find.byKey(const Key('doc-filter-paid')));
    await tester.pumpAndSettle();
    final last = server.calls.lastWhere(
      (c) => c.path == 'list/PurchaseInvoice',
    );
    expect(last.query['filter.status'], 'paid');
    expect(last.query['sort_by'], 'pi.created_at');
    expect(find.text('No purchase bills yet.'), findsOneWidget);
  });

  testWidgets('a draft purchase is saved into stock, then paid in part', (
    tester,
  ) async {
    final server = purchaseServer();
    await pumpOffice(tester, const PurchaseDetailScreen(id: 9), server: server);
    expect(find.text('Sri Murugan Rice Mill'), findsWidgets);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);
    expect(find.byKey(const Key('purchase-pay')), findsNothing);

    await tester.tap(find.byKey(const Key('purchase-record')));
    await tester.pumpAndSettle();
    expect(find.text('Save this purchase and add the stock?'), findsOneWidget);
    await tester.tap(find.text('Save and add stock').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/PurchaseInvoice/record').single.body, {'id': 9});
    expect(find.byKey(const Key('purchase-record')), findsNothing);

    await tester.tap(find.byKey(const Key('purchase-pay')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pay-amount')), '900');
    await tester.tap(find.byKey(const Key('pay-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('That is more than the ₹840 still to pay.'),
      findsOneWidget,
    );
    expect(server.posts('task/PurchaseInvoice/pay'), isEmpty);

    await tester.enterText(find.byKey(const Key('pay-amount')), '500');
    await tester.tap(find.byKey(const Key('pay-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/PurchaseInvoice/pay').single.body;
    expect(body['id'], 9);
    expect(body['amount'], 500);
    expect(body['method'], 'cash');
    expect(find.text('Part paid'), findsOneWidget);
  });

  testWidgets('a supplier bill is filled in from a purchase order', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'task/Inventory/overview',
        (_) => {
          'locations': [
            {'id': 1, 'name': 'Main shop', 'active': 1},
            {'id': 2, 'name': 'Godown', 'active': 1},
          ],
          'defaultId': 1,
        },
      )
      ..on(
        'item/PurchaseOrder',
        (_) => {
          'id': 5,
          'number': 'PO-0005',
          'status': 'sent',
          'supplier_id': 21,
          'supplier_name': 'Sri Murugan Rice Mill',
          'location_id': 2,
        },
      )
      ..on('list/PurchaseOrder:items', (_) => [riceIn])
      ..on('task/PurchaseInvoice/create', (_) => {'id': 9})
      ..on('item/PurchaseInvoice', (_) => purchase())
      ..on('list/PurchaseInvoice:items', (_) => [riceIn])
      ..on('list/PurchaseInvoice:payments', (_) => []);
    await pumpOffice(
      tester,
      opener(const PurchaseFormScreen(orderId: 5)),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Sri Murugan Rice Mill'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);
    expect(find.text('Godown'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('purchase-their-number')),
      'SM/118',
    );
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/PurchaseInvoice/create').single.body;
    expect(body['supplier_id'], 21);
    expect(body['po_id'], 5);
    expect(body['supplier_inv_no'], 'SM/118');
    expect(body['location_id'], 2);
    expect(body['notes'], 'Against order PO-0005');
    final line = (body['items'] as List).single as Map;
    expect(line['batch_no'], 'B-77');
    expect(line['expiry_date'], '2027-06-30');
    expect(find.byType(PurchaseDetailScreen), findsOneWidget);
  });

  testWidgets('a new purchase needs a supplier', (tester) async {
    final server = OfficeServer()
      ..on('task/Inventory/overview', (_) => {'locations': []});
    await pumpOffice(
      tester,
      opener(const PurchaseFormScreen()),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Pick the supplier.'), findsOneWidget);
    expect(server.posts('task/PurchaseInvoice/create'), isEmpty);
  });

  testWidgets('receiving an order warns about counting stock twice', (
    tester,
  ) async {
    var status = 'sent';
    final server = OfficeServer()
      ..on(
        'item/PurchaseOrder',
        (_) => {
          'id': 5,
          'number': 'PO-0005',
          'status': status,
          'supplier_id': 21,
          'supplier_name': 'Sri Murugan Rice Mill',
          'order_date': '2026-12-10',
          'subtotal': 800,
          'tax_total': 40,
          'total': 840,
        },
      )
      ..on('list/PurchaseOrder:items', (_) => [riceIn])
      ..on('task/PurchaseOrder/receive', (_) {
        status = 'received';
        return null;
      });
    await pumpOffice(
      tester,
      const PurchaseOrderDetailScreen(id: 5),
      server: server,
    );
    expect(find.byKey(const Key('order-send')), findsNothing);
    await tester.tap(find.byKey(const Key('order-receive')));
    await tester.pumpAndSettle();
    expect(find.textContaining('adds the stock again'), findsOneWidget);
    await tester.tap(find.text('Mark received').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/PurchaseOrder/receive').single.body, {'id': 5});
    expect(find.text('Order marked as received'), findsOneWidget);
    expect(find.byKey(const Key('order-receive')), findsNothing);
    expect(find.byKey(const Key('order-bill')), findsOneWidget);
  });

  testWidgets('items go back to the supplier, then come off the bill', (
    tester,
  ) async {
    var status = 'draft';
    final server = purchaseServer(status: 'recorded')
      ..on('task/PurchaseReturn/create', (_) => {'id': 4})
      ..on(
        'item/PurchaseReturn',
        (_) => {
          'id': 4,
          'number': 'PR-0004',
          'status': status,
          'pi_id': 9,
          'pi_number': 'PUR-0009',
          'pi_total': 840,
          'supplier_name': 'Sri Murugan Rice Mill',
          'reason': 'defective',
          'return_date': '2026-12-16',
          'subtotal': 400,
          'tax_total': 20,
          'total': 420,
        },
      )
      ..on(
        'list/PurchaseReturn:items',
        (_) => [
          {...riceIn, 'quantity': 1, 'total': 420},
        ],
      )
      ..on('task/PurchaseReturn/issue', (_) {
        status = 'issued';
        return null;
      })
      ..on('task/PurchaseReturn/adjust', (_) {
        status = 'adjusted';
        return {'invoice_balance': 420};
      });
    await pumpOffice(
      tester,
      opener(const PurchaseReturnFormScreen(purchaseId: 9)),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/PurchaseReturn/create').single.body;
    expect(body['pi_id'], 9);
    expect(body['reason'], 'defective');
    final line = (body['items'] as List).single as Map;
    expect(line.containsKey('discount_pct'), isFalse);
    expect(line['batch_no'], 'B-77');

    expect(find.byType(PurchaseReturnDetailScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('return-next')));
    await tester.pumpAndSettle();
    expect(find.text('Send this return?'), findsOneWidget);
    await tester.tap(find.text('Send return').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/PurchaseReturn/issue').single.body, {'id': 4});

    await tester.tap(find.byKey(const Key('return-next')));
    await tester.pumpAndSettle();
    expect(find.text('Take this off purchase PUR-0009?'), findsOneWidget);
    await tester.tap(find.text('Take it off').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/PurchaseReturn/adjust').single.body, {'id': 4});
    expect(
      find.text('Done. ₹420 still to pay on the purchase.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('return-next')), findsNothing);
  });
}
