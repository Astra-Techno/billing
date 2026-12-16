import 'format.dart';

/// Builds the GSTR-1 JSON file that the GST portal's offline tool takes,
/// the same way the web GST Returns page does.

/// An inter-state bill to a buyer with no GSTIN above this goes in B2CL
/// instead of B2CS. Kept the same as the web page.
const b2clLimit = 250000;

double _r2(num n) => (n * 100).roundToDouble() / 100;

/// 16-12-2026 from 2026-12-16.
String gstDate(Object? d) {
  final s = '${d ?? ''}'.split(' ').first;
  final p = s.split('-');
  return p.length == 3 ? '${p[2]}-${p[1]}-${p[0]}' : s;
}

const _uqc = {
  'Nos': 'NOS',
  'Pcs': 'NOS',
  'Set': 'NOS',
  'Pair': 'NOS',
  'Kg': 'KGS',
  'Ltr': 'LTR',
  'Mtr': 'MTS',
  'Box': 'BOX',
  'Hrs': 'OTH',
};

/// The filing period code: month and year, e.g. 122026. For a quarter it is
/// the quarter's last month.
String filingPeriod(int month, int year) =>
    '${month.toString().padLeft(2, '0')}$year';

/// Totals of the bills going into the file.
class GstTotals {
  double taxable = 0, cgst = 0, sgst = 0, igst = 0, total = 0;
  int business = 0, retail = 0;

  double get gst => _r2(cgst + sgst + igst);
}

GstTotals gstTotals(
  List<Map<String, dynamic>> bills,
  Map<Object?, List<Map<String, dynamic>>> items,
) {
  final t = GstTotals();
  for (final b in bills) {
    if ('${b['client_gstin'] ?? ''}'.isNotEmpty) {
      t.business++;
    } else {
      t.retail++;
    }
    for (final it in items[b['id']] ?? const <Map<String, dynamic>>[]) {
      t.taxable += toNum(it['taxable_amt']);
      t.cgst += toNum(it['cgst_amt']);
      t.sgst += toNum(it['sgst_amt']);
      t.igst += toNum(it['igst_amt']);
      t.total += toNum(it['total']);
    }
  }
  t
    ..taxable = _r2(t.taxable)
    ..cgst = _r2(t.cgst)
    ..sgst = _r2(t.sgst)
    ..igst = _r2(t.igst)
    ..total = _r2(t.total);
  return t;
}

/// The GSTR-1 JSON for [bills], with each bill's lines in [items] by bill id.
/// [stateCodes] maps a state name to its two-digit code.
Map<String, dynamic> buildGstr1({
  required String gstin,
  required String period,
  required List<Map<String, dynamic>> bills,
  required Map<Object?, List<Map<String, dynamic>>> items,
  required Map<String, String> stateCodes,
}) {
  final b2b = <String, List<Map<String, dynamic>>>{};
  final b2cl = <String, List<Map<String, dynamic>>>{};
  final b2cs = <String, Map<String, dynamic>>{};
  final hsn = <String, Map<String, dynamic>>{};

  for (final bill in bills) {
    final lines = items[bill['id']] ?? const <Map<String, dynamic>>[];
    final pos = stateCodes['${bill['place_of_supply_name'] ?? ''}'] ?? '99';
    final ctin = '${bill['client_gstin'] ?? ''}';
    final total = toNum(bill['total']);
    final inter = bill['supply_type'] == 'inter';
    final idt = gstDate(bill['issue_date']);

    // Lines grouped by GST rate.
    final rates = <double, Map<String, double>>{};
    for (final it in lines) {
      final g = rates.putIfAbsent(
        toNum(it['gst_rate']),
        () => {'txval': 0, 'cgst': 0, 'sgst': 0, 'igst': 0},
      );
      g['txval'] = g['txval']! + toNum(it['taxable_amt']);
      g['cgst'] = g['cgst']! + toNum(it['cgst_amt']);
      g['sgst'] = g['sgst']! + toNum(it['sgst_amt']);
      g['igst'] = g['igst']! + toNum(it['igst_amt']);
    }
    final groups = [
      for (final e in rates.entries)
        (
          rt: _num(e.key),
          txval: _r2(e.value['txval']!),
          cgst: _r2(e.value['cgst']!),
          sgst: _r2(e.value['sgst']!),
          igst: _r2(e.value['igst']!),
        ),
    ];

    if (ctin.isNotEmpty) {
      b2b.putIfAbsent(ctin, () => []).add({
        'inum': '${bill['number'] ?? ''}',
        'idt': idt,
        'val': _r2(total),
        'pos': pos,
        'rchrg': 'N',
        'inv_typ': 'R',
        'itms': [
          for (var i = 0; i < groups.length; i++)
            {
              'num': i + 1,
              'itm_det': {
                'txval': groups[i].txval,
                'rt': groups[i].rt,
                'camt': groups[i].cgst,
                'samt': groups[i].sgst,
                'iamt': groups[i].igst,
                'csamt': 0,
              },
            },
        ],
      });
    } else if (inter && total > b2clLimit) {
      b2cl.putIfAbsent(pos, () => []).add({
        'inum': '${bill['number'] ?? ''}',
        'idt': idt,
        'val': _r2(total),
        'itms': [
          for (var i = 0; i < groups.length; i++)
            {
              'num': i + 1,
              'itm_det': {
                'txval': groups[i].txval,
                'rt': groups[i].rt,
                'iamt': groups[i].igst,
                'csamt': 0,
              },
            },
        ],
      });
    } else {
      for (final g in groups) {
        final row = b2cs.putIfAbsent(
          '${pos}_${g.rt}',
          () => {
            'sply_tp': inter ? 'INTER' : 'INTRA',
            'pos': pos,
            'rt': g.rt,
            'txval': 0.0,
            'camt': 0.0,
            'samt': 0.0,
            'iamt': 0.0,
            'csamt': 0,
          },
        );
        row['txval'] = row['txval'] + g.txval;
        row['camt'] = row['camt'] + g.cgst;
        row['samt'] = row['samt'] + g.sgst;
        row['iamt'] = row['iamt'] + g.igst;
      }
    }

    for (final it in lines) {
      final code = '${it['hsn_sac'] ?? ''}';
      final rt = toNum(it['gst_rate']);
      final row = hsn.putIfAbsent(
        '${code.isEmpty ? 'NONE' : code}_$rt',
        () => {
          'hsn_sc': code,
          'desc': '${it['description'] ?? ''}',
          'uqc': _uqc['${it['unit'] ?? ''}'] ?? 'OTH',
          'qty': 0.0,
          'val': 0.0,
          'txval': 0.0,
          'rt': _num(rt),
          'camt': 0.0,
          'samt': 0.0,
          'iamt': 0.0,
          'csamt': 0,
        },
      );
      row['qty'] = row['qty'] + toNum(it['quantity']);
      row['val'] = row['val'] + toNum(it['total']);
      row['txval'] = row['txval'] + toNum(it['taxable_amt']);
      row['camt'] = row['camt'] + toNum(it['cgst_amt']);
      row['samt'] = row['samt'] + toNum(it['sgst_amt']);
      row['iamt'] = row['iamt'] + toNum(it['igst_amt']);
    }
  }

  Map<String, dynamic> rounded(Map<String, dynamic> m, List<String> keys) => {
    ...m,
    for (final k in keys) k: _r2(m[k] as num),
  };

  final hsnRows = hsn.values.toList();
  return {
    'gstin': gstin,
    'fp': period,
    'version': 'GST3.0.4',
    'b2b': [
      for (final e in b2b.entries) {'ctin': e.key, 'inv': e.value},
    ],
    'b2cs': [
      for (final r in b2cs.values)
        rounded(r, ['txval', 'camt', 'samt', 'iamt']),
    ],
    'b2cl': [
      for (final e in b2cl.entries) {'pos': e.key, 'inv': e.value},
    ],
    'hsn': {
      'data': [
        for (var i = 0; i < hsnRows.length; i++)
          {
            'num': i + 1,
            ...rounded(hsnRows[i], [
              'qty',
              'val',
              'txval',
              'camt',
              'samt',
              'iamt',
            ]),
          },
      ],
    },
  };
}

/// 18 rather than 18.0, as the portal's tool writes rates.
num _num(double v) => v == v.roundToDouble() ? v.round() : v;
