import 'package:ai_billing/screens/bill_detail_screen.dart';
import 'package:ai_billing/screens/office/challans.dart';
import 'package:ai_billing/screens/office/credit_notes.dart';
import 'package:ai_billing/screens/office/invoice_form_screen.dart';
import 'package:ai_billing/screens/office/quotes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'forms_test.dart' show billServer;
import 'office_rig.dart';

Map<String, dynamic> quote({String status = 'draft'}) => {
  'id': 3,
  'number': 'QT-0003',
  'type': 'quote',
  'status': status,
  'client_id': 7,
  'client_name': 'Lakshmi Traders',
  'client_mobile': '9840012345',
  'issue_date': '2026-12-10',
  'valid_until': '2027-01-09',
  'place_of_supply': 33,
  'subtotal': 800,
  'discount': 0,
  'tax_total': 40,
  'total': 840,
  'notes': 'Prices hold for 30 days',
  'terms': '',
};

final riceRow = {
  'product_id': 11,
  'description': 'Ponni rice 5 kg',
  'hsn_sac': '1006',
  'unit': 'Bag',
  'quantity': 2,
  'unit_price': 400,
  'gst_rate': 5,
  'discount_pct': 0,
  'total': 840,
};

OfficeServer quoteServer({String status = 'draft'}) => OfficeServer()
  ..on('item/Quote', (_) => quote(status: status))
  ..on('list/Quote:items', (_) => [riceRow])
  ..on('item/Client', (_) => {'id': 7, 'state_id': 33});

void main() {
  testWidgets('quotes list searches by status', (tester) async {
    final server = OfficeServer()
      ..on(
        'list/Quote',
        (c) => [
          if (c.query['filter.status'] != 'accepted')
            {
              'id': 3,
              'number': 'QT-0003',
              'status': 'draft',
              'client_name': 'Lakshmi Traders',
              'issue_date': '2026-12-10',
              'total': 840,
            },
        ],
      );
    await pumpOffice(tester, const QuotesScreen(), server: server);
    expect(find.text('QT-0003'), findsOneWidget);
    expect(find.text('₹840'), findsOneWidget);

    await tester.tap(find.byKey(const Key('doc-filter-accepted')));
    await tester.pumpAndSettle();
    final last = server.calls.lastWhere((c) => c.path == 'list/Quote');
    expect(last.query['filter.status'], 'accepted');
    expect(last.query['sort_by'], 'q.created_at');
    expect(find.text('No quotes yet.'), findsOneWidget);
  });

  testWidgets('a sent quote is accepted, then made into a bill', (
    tester,
  ) async {
    var status = 'sent';
    final server = billServer()
      ..on('item/Quote', (_) => quote(status: status))
      ..on('list/Quote:items', (_) => [riceRow])
      ..on('task/Quote/accept', (_) {
        status = 'accepted';
        return null;
      })
      ..on('task/Quote/convertToInvoice', (_) => {'invoice_id': 41});
    await pumpOffice(tester, const QuoteDetailScreen(id: 3), server: server);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);
    expect(find.byKey(const Key('quote-sent')), findsNothing);
    // Only a draft can be changed or deleted.
    expect(find.byKey(const Key('quote-menu')), findsNothing);

    await tester.tap(find.byKey(const Key('quote-accept')));
    await tester.pumpAndSettle();
    expect(server.posts('task/Quote/accept').single.body, {'id': 3});
    expect(find.text('Quote marked as accepted'), findsOneWidget);
    expect(find.byKey(const Key('quote-accept')), findsNothing);

    await tester.tap(find.byKey(const Key('quote-convert')));
    await tester.pumpAndSettle();
    expect(find.text('Make a bill from this quote?'), findsOneWidget);
    await tester.tap(find.text('Make bill').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/Quote/convertToInvoice').single.body, {'id': 3});
    expect(find.byType(BillDetailScreen), findsOneWidget);
    expect(find.text('INV-0041'), findsOneWidget);
  });

  testWidgets('change a draft quote and save it', (tester) async {
    final server = quoteServer()
      ..on('task/Quote/update', (_) => {'quote_id': 3});
    await pumpOffice(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const QuoteFormScreen(id: 3)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Change quote QT-0003'), findsOneWidget);
    expect(find.text('Lakshmi Traders'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Quote/update').single.body;
    expect(body['id'], 3);
    expect(body['client_id'], 7);
    expect(body['type'], 'quote');
    expect(body['issue_date'], '2026-12-10');
    expect(body['valid_until'], '2027-01-09');
    expect(body['notes'], 'Prices hold for 30 days');
    expect((body['items'] as List).single['product_id'], 11);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a new quote needs a customer', (tester) async {
    final server = OfficeServer();
    await pumpOffice(tester, const QuoteFormScreen(), server: server);
    expect(find.text('Pick a customer'), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Pick a customer for the quote.'), findsOneWidget);
    expect(server.posts('task/Quote/create'), isEmpty);
  });

  testWidgets('make a credit note from a bill, then issue it', (tester) async {
    var status = 'draft';
    final server = billServer()
      ..on(
        'list/Invoice:items',
        (_) => [
          {...riceRow, 'discount_pct': 10},
        ],
      )
      ..on('task/CreditNote/create', (_) => {'credit_note_id': 8})
      ..on(
        'item/CreditNote',
        (_) => {
          'id': 8,
          'number': 'CN-0008',
          'status': status,
          'reason': 'return',
          'issue_date': '2026-12-16',
          'invoice_id': 41,
          'invoice_number': 'INV-0041',
          'invoice_total': 840,
          'client_name': 'Lakshmi Traders',
          'subtotal': 720,
          'tax_total': 36,
          'total': 756,
        },
      )
      ..on('list/CreditNote:items', (_) => [riceRow])
      ..on('task/CreditNote/issue', (_) {
        status = 'issued';
        return {'number': 'CN-0008'};
      });
    await pumpOffice(tester, const BillDetailScreen(id: 41), server: server);

    await tester.tap(find.byKey(const Key('bill-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make credit note'));
    await tester.pumpAndSettle();
    expect(find.text('New credit note'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/CreditNote/create').single.body;
    expect(body['invoice_id'], 41);
    expect(body['reason'], 'return');
    final line = (body['items'] as List).single as Map;
    // The bill line's 10% discount is taken into the price.
    expect(line['unit_price'], 360);
    expect(line.containsKey('discount_pct'), isFalse);

    expect(find.byType(CreditNoteDetailScreen), findsOneWidget);
    expect(find.text('CN-0008'), findsOneWidget);
    expect(find.text('Bill INV-0041'), findsOneWidget);
    await tester.tap(find.byKey(const Key('credit-next')));
    await tester.pumpAndSettle();
    expect(find.text('Issue this credit note?'), findsOneWidget);
    expect(find.textContaining('go back into stock'), findsOneWidget);
    await tester.tap(find.text('Issue').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/CreditNote/issue').single.body, {'id': 8});
    expect(find.text('Take off the bill'), findsOneWidget);
  });

  testWidgets('a credit note more than the bill is stopped', (tester) async {
    final server = billServer()
      ..on(
        'list/Invoice:items',
        (_) => [
          {...riceRow, 'quantity': 5},
        ],
      );
    await pumpOffice(
      tester,
      const CreditNoteFormScreen(invoiceId: 41),
      server: server,
    );
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the bill'), findsOneWidget);
    expect(server.posts('task/CreditNote/create'), isEmpty);
  });

  testWidgets('a challan becomes a bill with today\'s prices', (tester) async {
    final server = billServer()
      ..on(
        'item/DeliveryChallan',
        (_) => {
          'id': 5,
          'number': 'DC-0005',
          'status': 'draft',
          'challan_date': '2026-12-12',
          'vehicle_no': 'TN 09 AB 1234',
          'client_id': 7,
          'client_name': 'Lakshmi Traders',
          'client_mobile': '9840012345',
        },
      )
      ..on(
        'list/DeliveryChallan:items',
        (_) => [
          {
            'product_id': 11,
            'description': 'Ponni rice 5 kg',
            'unit': 'Bag',
            'quantity': 3,
          },
        ],
      )
      ..on(
        'item/Product',
        (_) => {
          'id': 11,
          'name': 'Ponni rice',
          'price': 420,
          'gst_rate': 5,
          'price_includes_tax': 1,
          'unit': 'Bag',
        },
      );
    await pumpOffice(tester, const ChallanDetailScreen(id: 5), server: server);
    expect(find.text('TN 09 AB 1234'), findsOneWidget);
    await tester.tap(find.byKey(const Key('challan-bill')));
    await tester.pumpAndSettle();
    expect(find.byType(InvoiceFormScreen), findsOneWidget);
    expect(find.text('Lakshmi Traders'), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);
    // 3 bags at 400 before GST, 5% GST: 1,260.
    expect(find.text('Save bill · ₹1,260'), findsOneWidget);
  });

  testWidgets('a challan is saved without prices', (tester) async {
    final server = OfficeServer()
      ..on(
        'item/DeliveryChallan',
        (_) => {
          'id': 5,
          'number': 'DC-0005',
          'challan_date': '2026-12-12',
          'client_id': 7,
          'client_name': 'Lakshmi Traders',
        },
      )
      ..on('list/DeliveryChallan:items', (_) => [riceRow])
      ..on('task/DeliveryChallan/update', (_) => {'id': 5});
    await pumpOffice(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ChallanFormScreen(id: 5),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      server: server,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('challan-vehicle')),
        matching: find.byType(TextField),
      ),
      'TN 09 AB 1234',
    );
    await tester.ensureVisible(find.byKey(const Key('form-save')));
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/DeliveryChallan/update').single.body;
    expect(body['vehicle_no'], 'TN 09 AB 1234');
    expect(body['client_id'], 7);
    final line = (body['items'] as List).single as Map;
    expect(line['quantity'], 2);
    expect(line.containsKey('unit_price'), isFalse);
  });
}
