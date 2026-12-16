import 'package:ai_billing/core/gstr1.dart';
import 'package:ai_billing/screens/office/gst_returns.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final items = {
    1: [
      {
        'hsn_sac': '1006',
        'description': 'Rice',
        'unit': 'Kg',
        'quantity': 10,
        'gst_rate': 5,
        'taxable_amt': 800,
        'cgst_amt': 20,
        'sgst_amt': 20,
        'igst_amt': 0,
        'total': 840,
      },
    ],
    2: [
      {
        'hsn_sac': '1006',
        'description': 'Rice',
        'unit': 'Kg',
        'quantity': 5,
        'gst_rate': 5,
        'taxable_amt': 400,
        'cgst_amt': 10,
        'sgst_amt': 10,
        'igst_amt': 0,
        'total': 420,
      },
    ],
  };
  final bills = [
    {
      'id': 1,
      'number': 'INV-1',
      'issue_date': '2026-11-03',
      'client_gstin': '33BBBBB1111B1Z5',
      'place_of_supply_name': 'Tamil Nadu',
      'supply_type': 'intra',
      'total': 840,
    },
    {
      'id': 2,
      'number': 'INV-2',
      'issue_date': '2026-11-04',
      'client_gstin': null,
      'place_of_supply_name': 'Tamil Nadu',
      'supply_type': 'intra',
      'total': 420,
    },
  ];

  test('builds B2B, B2CS and HSN sections', () {
    final j = buildGstr1(
      gstin: '33AAAAA0000A1Z5',
      period: '112026',
      bills: bills,
      items: items,
      stateCodes: {'Tamil Nadu': '33'},
    );
    expect(j['fp'], '112026');
    final b2b = j['b2b'] as List;
    expect(b2b.single['ctin'], '33BBBBB1111B1Z5');
    final inv = (b2b.single['inv'] as List).single as Map;
    expect(inv['idt'], '03-11-2026');
    expect(inv['pos'], '33');
    expect(inv['itms'][0]['itm_det'], {
      'txval': 800,
      'rt': 5,
      'camt': 20,
      'samt': 20,
      'iamt': 0,
      'csamt': 0,
    });
    final b2cs = (j['b2cs'] as List).single as Map;
    expect(b2cs['sply_tp'], 'INTRA');
    expect(b2cs['txval'], 400);
    final hsn = (j['hsn']['data'] as List).single as Map;
    expect(hsn['hsn_sc'], '1006');
    expect(hsn['uqc'], 'KGS');
    expect(hsn['qty'], 15);
    expect(hsn['txval'], 1200);
  });

  test('totals count business and retail bills', () {
    final t = gstTotals(bills, items);
    expect(t.business, 1);
    expect(t.retail, 1);
    expect(t.gst, 60);
  });

  test('a quarter covers its three months and files under the last', () {
    const q4 = GstPeriod.quarter(2026, 4);
    expect(q4.from, '2027-01-01');
    expect(q4.to, '2027-03-31');
    expect(q4.code, '032027');
    const nov = GstPeriod.month(2026, 11);
    expect(nov.code, '112026');
    expect(nov.to, '2026-11-30');
  });
}
