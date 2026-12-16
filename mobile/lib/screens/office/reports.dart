import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/form_bits.dart';
import 'money_bits.dart';

/// The period a report covers.
typedef ReportPeriod = ({String from, String to, String label});

/// This month, last month, or the financial year so far.
List<(String, ReportPeriod)> reportPeriods([DateTime? now]) {
  final n = now ?? DateTime.now();
  final thisMonth = DateTime(n.year, n.month);
  final lastMonth = DateTime(n.year, n.month - 1);
  final (f1, t1) = monthRange(thisMonth);
  final (f2, t2) = monthRange(lastMonth);
  final fyStart = n.month >= 4 ? n.year : n.year - 1;
  return [
    ('month', (from: f1, to: t1, label: monthLabel(thisMonth))),
    ('last', (from: f2, to: t2, label: monthLabel(lastMonth))),
    (
      'year',
      (
        from: '$fyStart-04-01',
        to: ymd(n),
        label: t('Financial year {fy}', {'fy': financialYear(n)}),
      ),
    ),
  ];
}

/// Sales, expenses, money in and unpaid bills, as on the web Reports page.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.now});

  /// For tests; today when null.
  final DateTime? now;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

/// One block of the report and what went wrong loading it, if anything.
class _Part<T> {
  T? data;
  String? error;
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final _periods = reportPeriods(widget.now);
  String _key = 'month';
  bool _loading = true;
  int _seq = 0;

  final _sales = _Part<({double revenue, double gst, double collected})>();
  final _spent =
      _Part<({double total, double gst, List<(String, double)> byCategory})>();
  final _money = _Part<({double total, List<(String, double)> byMethod})>();
  final _unpaid =
      _Part<({double total, int bills, List<(String, double)> ages})>();

  ReportPeriod get _period => _periods.firstWhere((p) => p.$1 == _key).$2;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _part<T>(_Part<T> part, Future<T> Function() fetch) async {
    try {
      part.data = await fetch();
      part.error = null;
    } on ApiException catch (e) {
      part.data = null;
      part.error = e.message;
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _loading = true);
    final api = SessionScope.read(context).api;
    final p = _period;
    final fy = financialYear(DateTime.parse(p.from));
    final fromMonth = p.from.substring(0, 7);
    final toMonth = p.to.substring(0, 7);
    await Future.wait([
      _part(_sales, () async {
        final res = await api.list('Report:profitLoss', {
          'financial_year': fy,
          'limit': 100,
        });
        double revenue = 0, gst = 0, collected = 0;
        for (final r in res.rows) {
          final m = '${r['month'] ?? ''}';
          if (m.compareTo(fromMonth) < 0 || m.compareTo(toMonth) > 0) continue;
          revenue += toNum(r['revenue']);
          gst += toNum(r['gst_collected']);
          collected += toNum(r['collected']);
        }
        return (revenue: revenue, gst: gst, collected: collected);
      }),
      _part(_spent, () async {
        final res = await api.list('Expense', {
          'filter.from_date': p.from,
          'filter.to_date': p.to,
          'limit': 1000,
        });
        double total = 0, gst = 0;
        final cats = <String, double>{};
        for (final r in res.rows) {
          final amount = toNum(r['total_amount']);
          total += amount;
          gst += toNum(r['gst_amount']);
          final name = '${r['category_name'] ?? ''}'.trim();
          final key = name.isEmpty ? t('No category') : name;
          cats[key] = (cats[key] ?? 0) + amount;
        }
        final byCategory = [for (final e in cats.entries) (e.key, e.value)]
          ..sort((a, b) => b.$2.compareTo(a.$2));
        return (total: total, gst: gst, byCategory: byCategory);
      }),
      _part(_money, () async {
        final res = await api.list('Report:paymentCollection', {
          'filter.from_date': p.from,
          'filter.to_date': p.to,
          'limit': 1000,
        });
        double total = 0;
        final methods = <String, double>{};
        for (final r in res.rows) {
          final amount = toNum(r['amount']);
          total += amount;
          final m = methodWords(r['method']);
          methods[m] = (methods[m] ?? 0) + amount;
        }
        final byMethod = [for (final e in methods.entries) (e.key, e.value)]
          ..sort((a, b) => b.$2.compareTo(a.$2));
        return (total: total, byMethod: byMethod);
      }),
      _part(_unpaid, () async {
        final res = await api.list('Report:ageing', {'limit': 1000});
        double total = 0;
        final buckets = <String, double>{
          'current': 0,
          '1-30_days': 0,
          '31-60_days': 0,
          '61-90_days': 0,
          '90plus_days': 0,
        };
        for (final r in res.rows) {
          final due = toNum(r['amount_due']);
          total += due;
          final b = '${r['ageing_bucket'] ?? 'current'}';
          buckets[b] = (buckets[b] ?? 0) + due;
        }
        final words = {
          'current': t('Not yet due'),
          '1-30_days': t('Late up to 30 days'),
          '31-60_days': t('Late 31 to 60 days'),
          '61-90_days': t('Late 61 to 90 days'),
          '90plus_days': t('Late over 90 days'),
        };
        return (
          total: total,
          bills: res.rows.length,
          ages: [
            for (final e in buckets.entries)
              if (e.value > 0) (words[e.key] ?? e.key, e.value),
          ],
        );
      }),
    ]);
    if (mounted && seq == _seq) setState(() => _loading = false);
  }

  Widget _section<T>(
    String title,
    _Part<T> part,
    List<Widget> Function(T data) build,
  ) {
    final data = part.data;
    return FormSection(
      title: title,
      children: data != null
          ? build(data)
          : [
              Text(
                part.error ?? t('Could not load this part.'),
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final sales = _sales.data;
    final spent = _spent.data;
    return Scaffold(
      appBar: AppBar(title: Text(t('Reports'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final (key, p) in _periods)
                  ChoiceChip(
                    key: Key('report-$key'),
                    label: Text(p.label),
                    selected: _key == key,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _key = key);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading && sales == null && spent == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (sales != null && spent != null)
                Card(
                  key: const Key('report-result'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Builder(
                      builder: (context) {
                        final net = sales.revenue - (spent.total - spent.gst);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Figure(
                              net >= 0
                                  ? t('Sales less expenses')
                                  : t('Expenses more than sales by'),
                              inr(net.abs()),
                              color: net >= 0
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t(
                                'Sales before GST, less expenses before GST. '
                                'The cost of stock you bought is not taken off.',
                              ),
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              _section(
                t('Sales'),
                _sales,
                (d) => [
                  InfoRow(t('Sales before GST'), inr(d.revenue), bold: true),
                  InfoRow(t('GST on sales'), inr(d.gst)),
                  InfoRow(t('Received against these bills'), inr(d.collected)),
                ],
              ),
              _section(
                t('Expenses'),
                _spent,
                (d) => [
                  InfoRow(t('Spent'), inr(d.total), bold: true),
                  InfoRow(t('GST in expenses'), inr(d.gst)),
                  for (final (name, amount) in d.byCategory.take(6))
                    InfoRow(name, inr(amount)),
                ],
              ),
              _section(
                t('Money received'),
                _money,
                (d) => [
                  InfoRow(t('Total received'), inr(d.total), bold: true),
                  for (final (name, amount) in d.byMethod)
                    InfoRow(name, inr(amount)),
                ],
              ),
              _section(
                t('Unpaid bills today'),
                _unpaid,
                (d) => [
                  InfoRow(
                    t('{n} bills still to be paid', {'n': d.bills}),
                    inr(d.total),
                    bold: true,
                  ),
                  for (final (name, amount) in d.ages)
                    InfoRow(name, inr(amount)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
