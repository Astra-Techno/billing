import 'package:ai_billing/core/line_item.dart';
import 'package:ai_billing/core/statement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a price with GST inside becomes the price before tax', () {
    final l = LineItem.fromProduct({
      'id': 11,
      'name': 'Ponni rice 5 kg',
      'price': 420,
      'gst_rate': 5,
      'price_includes_tax': 1,
      'unit': 'Bag',
    });
    expect(l.unitPrice, 400);
    expect(l.total, 420);
    expect(l.toJson()['product_id'], 11);

    final bought = LineItem.fromProduct({
      'id': 11,
      'price': 420,
      'purchase_price': 350,
      'gst_rate': 5,
      'price_includes_tax': 1,
    }, buying: true);
    expect(bought.unitPrice, 350);

    // With no purchase price, buying starts from the selling price before tax.
    final noCost = LineItem.fromProduct({
      'id': 11,
      'price': 420,
      'purchase_price': 0,
      'gst_rate': 5,
      'price_includes_tax': 1,
    }, buying: true);
    expect(noCost.unitPrice, 400);
  });

  test('typed lines leave out the item id and batch unless asked', () {
    final l = LineItem(description: ' Labour ', unitPrice: 500, gstRate: 18)
      ..batchNo = 'B1'
      ..expiryDate = '2027-03-01';
    expect(l.toJson().containsKey('product_id'), isFalse);
    expect(l.toJson()['description'], 'Labour');
    expect(l.toJson().containsKey('batch_no'), isFalse);
    expect(l.toJson(withBatch: true)['batch_no'], 'B1');
    expect(l.toJson(withBatch: true)['expiry_date'], '2027-03-01');
  });

  test('a bill discount lowers the tax with it, and the total rounds', () {
    final items = [
      LineItem(description: 'A', quantity: 2, unitPrice: 100, gstRate: 18),
      LineItem(
        description: 'B',
        quantity: 1,
        unitPrice: 50,
        gstRate: 5,
        discountPct: 10,
      ),
    ];
    final plain = DocTotals(items);
    expect(plain.subtotal, 245);
    expect(plain.tax, closeTo(38.25, 0.001));
    expect(plain.total, 283);

    final pct = DocTotals(items, discountValue: 10);
    expect(pct.discount, closeTo(24.5, 0.001));
    expect(pct.tax, closeTo(38.25 * 0.9, 0.001));

    final amount = DocTotals(
      items,
      discountType: 'amount',
      discountValue: 9999,
    );
    expect(amount.discount, 245);
    expect(amount.total, 0);
  });

  test('statement brings the balance forward and skips drafts', () {
    final s = Statement(
      invoices: [
        {
          'id': 1,
          'number': 'INV-1',
          'issue_date': '2026-03-20',
          'total': 1000,
          'status': 'paid',
        },
        {
          'id': 2,
          'number': 'INV-2',
          'issue_date': '2026-04-05',
          'total': 500,
          'status': 'sent',
        },
        {
          'id': 3,
          'number': null,
          'issue_date': '2026-04-06',
          'total': 900,
          'status': 'draft',
        },
        {
          'id': 4,
          'number': 'INV-4',
          'issue_date': '2026-04-07',
          'total': 700,
          'status': 'cancelled',
        },
        {
          'id': 5,
          'number': 'INV-5',
          'issue_date': '2026-05-01',
          'total': 300,
          'status': 'partial',
        },
      ],
      payments: [
        {
          'invoice_id': 1,
          'invoice_number': 'INV-1',
          'payment_date': '2026-03-25',
          'amount': 600,
        },
        {
          'invoice_id': 2,
          'invoice_number': 'INV-2',
          'payment_date': '2026-04-05',
          'amount': 500,
          'reference': 'UPI 123',
        },
        {
          'invoice_id': 5,
          'invoice_number': 'INV-5',
          'payment_date': '2026-06-01',
          'amount': 100,
        },
      ],
      from: '2026-04-01',
      to: '2026-05-31',
    );
    expect(s.opening, 400);
    expect(s.rows.map((r) => r.ref), ['INV-2', 'INV-2 · UPI 123', 'INV-5']);
    expect(s.rows.map((r) => r.balance), [900, 400, 700]);
    expect(s.billed, 800);
    expect(s.paid, 500);
    expect(s.closing, 700);
    final csv = s.toCsv().split('\n');
    expect(csv.first, 'Date,Type,Reference,Debit,Credit,Balance');
    expect(csv[1], '2026-04-01,Opening balance,,,,400.00');
    expect(csv[3], '2026-04-05,Payment,"INV-2 · UPI 123",0.00,500.00,400.00');
    expect(csv[5], '2026-05-31,Closing balance,,800.00,500.00,700.00');
  });

  test('the financial year starts on 1 April', () {
    expect(financialYearStart(DateTime(2026, 12, 16)), DateTime(2026, 4, 1));
    expect(financialYearStart(DateTime(2027, 2, 1)), DateTime(2026, 4, 1));
    expect(financialYearStart(DateTime(2027, 4, 1)), DateTime(2027, 4, 1));
  });
}
