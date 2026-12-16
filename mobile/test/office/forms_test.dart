import 'package:ai_billing/screens/bill_detail_screen.dart';
import 'package:ai_billing/screens/office/customer_form_screen.dart';
import 'package:ai_billing/screens/office/invoice_form_screen.dart';
import 'package:ai_billing/screens/office/statement_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';

Finder field(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Map<String, dynamic> bill({String status = 'sent'}) => {
  'id': 41,
  'number': 'INV-0041',
  'status': status,
  'client_id': 7,
  'client_name': 'Lakshmi Traders',
  'client_mobile': '9840012345',
  'invoice_type': 'tax_invoice',
  'issue_date': '2026-12-10',
  'due_date': '2027-01-09',
  'place_of_supply': 33,
  'discount_type': 'percent',
  'discount_value': 5,
  'notes': 'Thank you',
  'terms': '',
  'is_recurring': 0,
  'subtotal': 800,
  'tax_total': 40,
  'total': 840,
  'amount_paid': 0,
  'amount_due': 840,
};

OfficeServer billServer({String status = 'sent'}) => OfficeServer()
  ..on('item/Invoice', (_) => bill(status: status))
  ..on(
    'list/Invoice:items',
    (_) => [
      {
        'product_id': 11,
        'description': 'Ponni rice 5 kg',
        'hsn_sac': '1006',
        'unit': 'Bag',
        'quantity': 2,
        'unit_price': 400,
        'gst_rate': 5,
        'discount_pct': 0,
        'total': 840,
      },
    ],
  )
  ..on('list/Invoice:payments', (_) => [])
  ..on('item/Client', (_) => {'id': 7, 'state_id': 33, 'credit_days': 15});

void main() {
  testWidgets('add a customer with the full form', (tester) async {
    final server = OfficeServer()
      ..on('task/Client/create', (_) => {'client_id': 9});
    await pumpOffice(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () async {
                final id = await openCustomerForm(context);
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('saved $id')));
                }
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the name (at least 2 letters).'), findsOneWidget);

    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();
    await tester.enterText(field('client-name'), 'Lakshmi Traders');
    await tester.enterText(field('client-mobile'), '9840012345');
    await tester.enterText(field('client-gstin'), '33abc');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('A GSTIN has 15'), findsOneWidget);
    expect(server.posts('task/Client/create'), isEmpty);

    await tester.enterText(field('client-gstin'), '33abcde1234f1z5');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Client/create').single.body;
    expect(body['name'], 'Lakshmi Traders');
    expect(body['type'], 'business');
    expect(body['gstin'], '33ABCDE1234F1Z5');
    expect(body['mobile'], '9840012345');
    expect(body['credit_days'], 30);
    expect(find.text('saved 9'), findsOneWidget);
  });

  testWidgets('make a new invoice with a typed item', (tester) async {
    final server = billServer()
      ..on('task/Invoice/create', (_) => {'invoice_id': 41});
    await pumpOffice(tester, const InvoiceFormScreen(), server: server);
    expect(find.text('Walk-in customer'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Add at least one item.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('add-typed')));
    await tester.tap(find.byKey(const Key('add-typed')));
    await tester.pumpAndSettle();
    await tester.enterText(field('line-desc'), 'Delivery charge');
    await tester.enterText(field('line-qty'), '1');
    await tester.enterText(field('line-price'), '150');
    await tester.tap(find.byKey(const Key('line-done')));
    await tester.pumpAndSettle();
    expect(find.text('Delivery charge'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Invoice/create').single.body;
    expect(body['client_id'], isNull);
    expect(body['invoice_type'], 'tax_invoice');
    expect(body['is_recurring'], false);
    final items = body['items'] as List;
    expect(items.single['description'], 'Delivery charge');
    expect(items.single['unit_price'], 150);
    expect(items.single.containsKey('product_id'), isFalse);
    // Saving opens the new bill.
    expect(find.byType(BillDetailScreen), findsOneWidget);
    expect(find.text('INV-0041'), findsOneWidget);
  });

  testWidgets('change a sent bill after a warning', (tester) async {
    final server = billServer()..on('task/Invoice/update', (_) => {});
    await pumpOffice(
      tester,
      const InvoiceFormScreen(id: 41, mode: InvoiceFormMode.edit),
      server: server,
    );
    expect(find.text('Change bill INV-0041'), findsOneWidget);
    expect(find.text('Lakshmi Traders'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Change a bill that was already sent?'), findsOneWidget);
    await tester.tap(find.text('Save changes').last);
    await tester.pumpAndSettle();

    final body = server.posts('task/Invoice/update').single.body;
    expect(body['id'], 41);
    expect(body['client_id'], 7);
    expect(body['issue_date'], '2026-12-10');
    expect(body['due_date'], '2027-01-09');
    expect(body['place_of_supply'], 33);
    expect(body['discount_value'], 5);
    expect(body['notes'], 'Thank you');
    expect((body['items'] as List).single['product_id'], 11);
  });

  testWidgets('cancel a bill from its menu', (tester) async {
    final server = billServer()..on('task/Invoice/cancel', (_) => {});
    await pumpOffice(tester, const BillDetailScreen(id: 41), server: server);
    await tester.tap(find.byKey(const Key('bill-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Edit bill'), findsOneWidget);
    expect(find.text('Copy as new bill'), findsOneWidget);
    await tester.tap(find.text('Cancel bill'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this bill?'), findsOneWidget);
    await tester.tap(find.text('Cancel bill').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/Invoice/cancel').single.body, {'id': 41});
    expect(find.text('Bill cancelled'), findsOneWidget);
  });

  testWidgets('a paid bill cannot be cancelled, and delete shows the server '
      'refusal', (tester) async {
    final server = billServer(status: 'paid')
      ..on(
        'task/Invoice/delete',
        (_) => 'Cannot delete — credit notes exist for this invoice.',
      );
    await pumpOffice(tester, const BillDetailScreen(id: 41), server: server);
    await tester.tap(find.byKey(const Key('bill-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Cancel bill'), findsNothing);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('credit notes exist'), findsOneWidget);
    expect(find.byType(BillDetailScreen), findsOneWidget);
  });

  testWidgets('a customer statement shows the balance and opens bills', (
    tester,
  ) async {
    final server = billServer()
      ..on(
        'item/Client',
        (_) => {'id': 7, 'name': 'Lakshmi Traders', 'outstanding_balance': 840},
      )
      ..on(
        'list/Invoice',
        (_) => [
          {
            'id': 30,
            'number': 'INV-0030',
            'issue_date': '2025-12-01',
            'total': 1000,
            'status': 'partial',
          },
          {
            'id': 41,
            'number': 'INV-0041',
            'issue_date': '2026-12-10',
            'total': 840,
            'status': 'sent',
          },
        ],
      )
      ..on(
        'list/Payment',
        (_) => [
          {
            'invoice_id': 30,
            'invoice_number': 'INV-0030',
            'payment_date': '2026-05-02',
            'amount': 1000,
          },
        ],
      );
    await pumpOffice(
      tester,
      const StatementScreen(clientId: 7, name: 'Lakshmi Traders'),
      server: server,
    );
    final invoiceCall = server.calls.firstWhere(
      (c) => c.path == 'list/Invoice',
    );
    expect(invoiceCall.query['filter.client_id'], '7');
    expect(find.text('Brought forward'), findsOneWidget);
    expect(find.text('₹1,000'), findsWidgets);
    expect(find.text('₹840 due'), findsWidgets);

    await tester.tap(find.text('Bill INV-0041'));
    await tester.pumpAndSettle();
    expect(find.byType(BillDetailScreen), findsOneWidget);
  });
}
