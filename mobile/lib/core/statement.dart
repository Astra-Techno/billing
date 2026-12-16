import 'format.dart';

/// One line of a customer statement.
class StatementRow {
  StatementRow({
    required this.date,
    required this.isBill,
    required this.ref,
    required this.debit,
    required this.credit,
    this.invoiceId,
  });

  final String date;
  final bool isBill;
  final String ref;
  final double debit;
  final double credit;
  final int? invoiceId;
  double balance = 0;
}

/// A customer's bills and payments between two dates, with the balance
/// brought forward from before [from]. Drafts and cancelled bills are left
/// out, because the customer never owed them.
class Statement {
  Statement({
    required List<Map<String, dynamic>> invoices,
    required List<Map<String, dynamic>> payments,
    required this.from,
    required this.to,
  }) {
    final all = <StatementRow>[];
    for (final i in invoices) {
      final status = '${i['status'] ?? ''}';
      if (status == 'draft' || status == 'cancelled') continue;
      all.add(
        StatementRow(
          date: '${i['issue_date'] ?? ''}',
          isBill: true,
          ref: '${i['number'] ?? '#${i['id']}'}',
          debit: toNum(i['total']),
          credit: 0,
          invoiceId: int.tryParse('${i['id']}'),
        ),
      );
    }
    for (final p in payments) {
      final ref = [
        if (p['invoice_number'] != null) '${p['invoice_number']}',
        if ('${p['reference'] ?? ''}'.isNotEmpty) '${p['reference']}',
      ].join(' · ');
      all.add(
        StatementRow(
          date: '${p['payment_date'] ?? ''}',
          isBill: false,
          ref: ref,
          debit: 0,
          credit: toNum(p['amount']),
          invoiceId: int.tryParse('${p['invoice_id'] ?? ''}'),
        ),
      );
    }
    // Bills before payments on the same day, so the balance never dips.
    all.sort((a, b) {
      final c = a.date.compareTo(b.date);
      if (c != 0) return c;
      return (a.isBill ? 0 : 1) - (b.isBill ? 0 : 1);
    });
    var running = 0.0;
    for (final r in all) {
      if (r.date.compareTo(from) < 0) {
        running += r.debit - r.credit;
        continue;
      }
      if (r.date.compareTo(to) > 0) continue;
      if (rows.isEmpty) opening = running;
      running += r.debit - r.credit;
      r.balance = running;
      rows.add(r);
      billed += r.debit;
      paid += r.credit;
    }
    if (rows.isEmpty) opening = running;
    closing = running;
  }

  final String from;
  final String to;
  final rows = <StatementRow>[];
  double opening = 0;
  double billed = 0;
  double paid = 0;
  double closing = 0;

  /// The statement as a spreadsheet file (CSV), like the web export.
  String toCsv() {
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final lines = [
      'Date,Type,Reference,Debit,Credit,Balance',
      '$from,Opening balance,,,,${opening.toStringAsFixed(2)}',
      for (final r in rows)
        [
          r.date,
          r.isBill ? 'Invoice' : 'Payment',
          q(r.ref),
          r.debit.toStringAsFixed(2),
          r.credit.toStringAsFixed(2),
          r.balance.toStringAsFixed(2),
        ].join(','),
      '$to,Closing balance,,${billed.toStringAsFixed(2)},'
          '${paid.toStringAsFixed(2)},${closing.toStringAsFixed(2)}',
    ];
    return '${lines.join('\n')}\n';
  }
}

/// 1 April of the financial year [d] falls in.
DateTime financialYearStart(DateTime d) =>
    DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);
