import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'waiting_bills_screen.dart';
import '../core/strings.dart';

/// Open a cashier shift with the cash in the drawer, see the sales in it,
/// and close it with the cash counted.
class ShiftScreen extends StatefulWidget {
  const ShiftScreen({super.key});

  @override
  State<ShiftScreen> createState() => _ShiftScreenState();
}

class _ShiftScreenState extends State<ShiftScreen> {
  final _opening = TextEditingController();
  final _counted = TextEditingController();
  final _note = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;

  /// The shift just closed, to show how the cash came out.
  Map<String, dynamic>? _closed;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _opening.dispose();
    _counted.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final session = SessionScope.read(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await session.shift.refresh(session.api);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  double? _amount(TextEditingController c) {
    final t = c.text.trim().replaceAll(',', '');
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    return v == null || v < 0 ? null : v;
  }

  Future<void> _open() async {
    final cash = _amount(_opening);
    if (cash == null) {
      showMessage(context, t('Enter the cash as a number'), error: true);
      return;
    }
    final session = SessionScope.read(context);
    setState(() => _busy = true);
    try {
      await session.shift.open(session.api, cash);
      _opening.clear();
      if (mounted) {
        showMessage(context, t('Shift open. Sales now count in it.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final counted = _amount(_counted);
    if (counted == null) {
      showMessage(
        context,
        t('Enter the cash counted as a number'),
        error: true,
      );
      return;
    }
    final session = SessionScope.read(context);
    final expected = toNum(session.shift.shift?['expected_cash']);
    final diff = counted - expected;
    final waiting = session.offline.bills.length;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Close this shift?')),
        content: Text(
          [
            t('Expected in drawer: {amount}', {'amount': inr(expected)}),
            t('Counted: {amount}', {'amount': inr(counted)}),
            differenceText(diff),
            if (waiting > 0)
              '\n${plural(waiting, '{n} sale is still on this phone and won\'t count in this shift.', '{n} sales are still on this phone and won\'t count in this shift.')}',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Close shift')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final closed = await session.shift.close(
        session.api,
        countedCash: counted,
        note: _note.text,
      );
      _counted.clear();
      _note.clear();
      if (mounted) setState(() => _closed = closed);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t('Cashier shift'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([session.shift, session.offline]),
        builder: (context, _) {
          if (_loading) {
            return const Center(child: CircularProgressIndicator());
          }
          final state = session.shift;
          final children = <Widget>[
            if (_error != null && !state.supported)
              ErrorRetry(_error!, onRetry: _refresh)
            else if (!state.supported)
              EmptyNote(
                t(
                  'Your server needs an update before shifts can be kept on the phone.',
                ),
                icon: Icons.update_rounded,
              )
            else if (_closed != null)
              _ClosedCard(
                shift: _closed!,
                onDone: () => setState(() => _closed = null),
              )
            else if (state.isOpen)
              ..._openShift(state.shift!, session.offline.bills.length)
            else
              ..._noShift(),
          ];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: children,
            ),
          );
        },
      ),
    );
  }

  List<Widget> _noShift() => [
    Padding(
      padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Text(
        t(
          'Open a shift with the cash in the drawer. Sales on this phone then '
          'count in it, and closing it shows whether the cash matches.',
        ),
        style: TextStyle(color: AppColors.muted),
      ),
    ),
    TextField(
      controller: _opening,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: t('Cash in drawer now'),
        prefixText: '₹ ',
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: _busy ? null : _open,
      child: Text(_busy ? t('Opening…') : t('Open shift')),
    ),
  ];

  List<Widget> _openShift(Map<String, dynamic> s, int waiting) => [
    Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('Open since {time}', {'time': openedWhen(s['opened_at'])}),

              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            _row(t('Bills'), '${toNum(s['invoice_count']).toInt()}'),
            _row(t('Cash sales'), inr(s['cash_sales'])),
            _row(t('UPI'), inr(s['upi_sales'])),
            _row(t('Card'), inr(s['card_sales'])),
            if (toNum(s['other_sales']) > 0)
              _row(t('Other'), inr(s['other_sales'])),
            _row(t('Opening cash'), inr(s['opening_cash'])),
            const Divider(height: 20),
            _row(
              t('Cash expected in drawer'),
              inr(s['expected_cash']),
              bold: true,
            ),
          ],
        ),
      ),
    ),
    if (waiting > 0) ...[
      const SizedBox(height: 12),
      Card(
        color: AppColors.warnSoft,
        child: ListTile(
          leading: const Icon(
            Icons.cloud_upload_outlined,
            color: AppColors.warn,
          ),
          title: Text(
            plural(
              waiting,
              '{n} sale is still on this phone',
              '{n} sales are still on this phone',
            ),
          ),
          subtitle: Text(t('Send them before closing so they count here.')),
          trailing: TextButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await sendWaitingBills(context);
                    if (mounted) await _refresh();
                    if (mounted) setState(() => _busy = false);
                  },
            child: Text(t('Send now')),
          ),
        ),
      ),
    ],
    const SizedBox(height: 16),
    TextField(
      controller: _counted,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: t('Cash counted in drawer'),
        prefixText: '₹ ',
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _note,
      maxLength: 500,
      decoration: InputDecoration(labelText: t('Note (optional)')),
    ),
    const SizedBox(height: 8),
    FilledButton(
      onPressed: _busy ? null : _close,
      child: Text(_busy ? t('Please wait…') : t('Close shift')),
    ),
  ];

  Widget _row(String label, String value, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: bold ? AppColors.ink : AppColors.muted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style.copyWith(color: AppColors.ink)),
        ],
      ),
    );
  }
}

class _ClosedCard extends StatelessWidget {
  const _ClosedCard({required this.shift, required this.onDone});

  final Map<String, dynamic> shift;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final diff = toNum(shift['cash_variance']);
    final ok = diff.abs() < 0.005;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('Shift closed'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              t('Expected in drawer: {amount}', {
                'amount': inr(shift['expected_cash']),
              }),
            ),
            Text(
              t('Counted: {amount}', {'amount': inr(shift['counted_cash'])}),
            ),

            const SizedBox(height: 8),
            Text(
              differenceText(diff),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: ok ? AppColors.success : AppColors.danger,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onDone, child: Text(t('Done'))),
          ],
        ),
      ),
    );
  }
}

/// "Cash matches", "Short by ₹10" or "Over by ₹10".
String differenceText(double diff) {
  if (diff.abs() < 0.005) return t('Cash matches');
  return diff < 0
      ? t('Short by {amount}', {'amount': inr(-diff)})
      : t('Over by {amount}', {'amount': inr(diff)});
}

/// "9:30 AM" today, else "14 Dec, 9:30 AM". The server sends its local time.
String openedWhen(dynamic value, [DateTime? now]) {
  final d = DateTime.tryParse('${value ?? ''}');
  if (d == null) return t('earlier');
  final n = now ?? DateTime.now();
  final time = DateFormat('h:mm a', dateLocale).format(d);
  return d.year == n.year && d.month == n.month && d.day == n.day
      ? time
      : '${DateFormat('d MMM', dateLocale).format(d)}, $time';
}
