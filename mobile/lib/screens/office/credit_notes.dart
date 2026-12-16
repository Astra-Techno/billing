import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/line_item.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../bill_detail_screen.dart';
import 'doc_list.dart';

/// The reasons the server takes for a credit note, with the words to show.
List<(String, String)> creditReasons() => [
  ('return', t('Goods returned')),
  ('discount', t('Discount after the bill')),
  ('correction', t('Correction to the bill')),
  ('other', t('Other')),
];

String creditReason(Object? r) =>
    creditReasons().firstWhere((e) => e.$1 == r, orElse: () => ('', '$r')).$2;

/// Credit notes given against bills, as on the web Credit notes page.
class CreditNotesScreen extends StatelessWidget {
  const CreditNotesScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Credit notes'),
    query: 'CreditNote',
    sortBy: 'cn.created_at',
    searchHint: t('Credit note, bill number or customer'),
    filters: [
      (null, t('All')),
      ('draft', t('Draft')),
      ('issued', t('Issued')),
      ('adjusted', t('Adjusted')),
    ],
    emptyText: t('No credit notes yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['client_name'] ?? ''}',
        if ('${r['invoice_number'] ?? ''}'.isNotEmpty)
          t('bill {number}', {'number': r['invoice_number']}),
        shortDate(r['issue_date']),
      ].join(' · '),
      amount: toNum(r['total']),
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreditNoteDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New credit note'),
    add: (context) async {
      final bill = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(builder: (_) => const PickBillScreen()),
      );
      if (bill == null || !context.mounted) return null;
      return openCreditNoteForm(context, int.parse('${bill['id']}'));
    },
  );
}

/// Opens the form for a new credit note against a bill.
Future<Object?> openCreditNoteForm(BuildContext context, int invoiceId) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreditNoteFormScreen(invoiceId: invoiceId),
      ),
    );

/// Picks the bill a credit note is for. Drafts and cancelled bills can't
/// have one, so they are left out.
class PickBillScreen extends StatefulWidget {
  const PickBillScreen({super.key});

  @override
  State<PickBillScreen> createState() => _PickBillScreenState();
}

class _PickBillScreenState extends State<PickBillScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final q = _search.text.trim();
    try {
      final res = await SessionScope.read(context).api.list('Invoice', {
        'limit': 50,
        'sort_by': 'i.created_at',
        'sort_order': 'desc',
        if (q.isNotEmpty) 'filter.search': '%$q%',
      });
      if (!mounted || seq != _seq) return;
      setState(
        () => _rows = [
          for (final r in res.rows)
            if (r['status'] != 'draft' && r['status'] != 'cancelled') r,
        ],
      );
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Which bill is it for?'))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            autofocus: true,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), _load);
            },
            decoration: InputDecoration(
              hintText: t('Bill number, customer or mobile'),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: _error != null
              ? ErrorRetry(_error!, onRetry: _load)
              : _loading && _rows.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _rows.isEmpty
              ? EmptyNote(t('No bill found.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    Card(
                      child: Column(
                        children: [
                          for (final r in _rows)
                            ListTile(
                              key: Key('pick-bill-${r['id']}'),
                              onTap: () => Navigator.of(context).pop(r),
                              title: Text(
                                '${r['number'] ?? ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  '${r['client_name'] ?? t('Walk-in')}',
                                  shortDate(r['issue_date']),
                                ].join(' · '),
                                style: const TextStyle(color: AppColors.muted),
                              ),
                              trailing: Text(
                                inr(r['total']),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    ),
  );
}

/// One credit note, with the next step: issue it, then take it off what
/// the customer owes on the bill.
class CreditNoteDetailScreen extends StatefulWidget {
  const CreditNoteDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<CreditNoteDetailScreen> createState() => _CreditNoteDetailState();
}

class _CreditNoteDetailState extends State<CreditNoteDetailScreen> {
  Map<String, dynamic>? _note;
  List<Map<String, dynamic>> _items = [];
  String? _error;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _error = null);
    try {
      final results = await Future.wait<Object>([
        api.item('CreditNote', {'id': widget.id}),
        api
            .list('CreditNote:items', {'credit_note_id': widget.id})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _note = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _issue() async {
    final isReturn = _note?['reason'] == 'return';
    final ok = await confirm(
      context,
      title: t('Issue this credit note?'),
      body: isReturn
          ? t(
              'Its number is fixed and the returned items go back into '
              'stock. It cannot be changed after this.',
            )
          : t('Its number is fixed. It cannot be changed after this.'),
      action: t('Issue'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'CreditNote', 'issue', {
      'id': widget.id,
    }, done: t('Credit note issued'));
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _adjust() async {
    final ok = await confirm(
      context,
      title: t('Take this off bill {number}?', {
        'number': _note?['invoice_number'] ?? '',
      }),
      body: t('{amount} comes off what the customer still owes on the bill.', {
        'amount': inr(_note?['total']),
      }),
      action: t('Take it off'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'CreditNote', 'adjust', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    notifyBillsChanged();
    showMessage(
      context,
      t('Done. {amount} still due on the bill.', {
        'amount': inr(data['invoice_balance'] ?? 0),
      }),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final n = _note;
    final status = '${n?['status'] ?? ''}';
    final billId = int.tryParse('${n?['invoice_id'] ?? ''}');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          n == null ? t('Credit note') : '${n['number'] ?? t('Credit note')}',
        ),
      ),
      body: n == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: '${n['client_name'] ?? ''}',
                    mobile: n['client_mobile']?.toString(),
                    amount: toNum(n['total']),
                    status: status,
                    lines: [
                      [
                        creditReason(n['reason']),
                        t('Dated {date}', {'date': shortDate(n['issue_date'])}),
                      ].join(' · '),
                    ],
                  ),
                  if (billId != null)
                    Card(
                      child: ListTile(
                        key: const Key('credit-bill'),
                        leading: const Icon(
                          Icons.receipt_long_outlined,
                          color: AppColors.primary,
                        ),
                        title: Text(
                          t('Bill {number}', {
                            'number': n['invoice_number'] ?? '',
                          }),
                        ),
                        subtitle: Text(inr(n['invoice_total'])),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => BillDetailScreen(id: billId),
                          ),
                        ),
                      ),
                    ),
                  ItemsCard(_items),
                  FormSection(
                    children: [
                      InfoRow(t('Subtotal'), inr(n['subtotal'])),
                      InfoRow(t('GST'), inr(n['tax_total'])),
                      InfoRow(t('Total'), inr(n['total']), bold: true),
                    ],
                  ),
                  if ('${n['notes'] ?? ''}'.isNotEmpty)
                    FormSection(
                      title: t('Notes'),
                      children: [Text('${n['notes']}')],
                    ),
                ],
              ),
            ),
      bottomNavigationBar:
          n == null || (status != 'draft' && status != 'issued')
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  key: const Key('credit-next'),
                  onPressed: _acting
                      ? null
                      : (status == 'draft' ? _issue : _adjust),
                  child: Text(
                    status == 'draft'
                        ? t('Issue credit note')
                        : t('Take off the bill'),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Makes a credit note against one bill. It starts with the bill's items;
/// remove the ones that are not coming back and lower the quantities.
class CreditNoteFormScreen extends StatefulWidget {
  const CreditNoteFormScreen({super.key, required this.invoiceId});

  final int invoiceId;

  @override
  State<CreditNoteFormScreen> createState() => _CreditNoteFormState();
}

class _CreditNoteFormState extends State<CreditNoteFormScreen> {
  Map<String, dynamic>? _bill;
  final _items = <LineItem>[];
  String _reason = 'return';
  String _date = today();
  final _notes = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    try {
      final results = await Future.wait<Object>([
        api.item('Invoice', {'id': widget.invoiceId}),
        api
            .list('Invoice:items', {'invoice_id': widget.invoiceId})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _bill = results[0] as Map<String, dynamic>;
        _items
          ..clear()
          ..addAll(
            (results[1] as List<Map<String, dynamic>>).map(_fromBillRow),
          );
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// A credit note line has no discount, so the bill line's discount is
  /// taken into its price.
  static LineItem _fromBillRow(Map<String, dynamic> r) {
    final l = LineItem.fromRow(r);
    if (l.discountPct > 0) {
      l.unitPrice =
          (l.unitPrice * (1 - l.discountPct / 100) * 100).roundToDouble() / 100;
      l.discountPct = 0;
    }
    return l;
  }

  Future<void> _save() async {
    if (_items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    final billTotal = toNum(_bill?['total']);
    final total = DocTotals(_items, roundOff: false).total;
    if (billTotal > 0 && total > billTotal + 0.5) {
      setState(
        () => _error = t(
          'The credit note comes to {amount}, which is more than the bill.',
          {'amount': inr(total)},
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final data = await SessionScope.read(context).api.task(
        'CreditNote',
        'create',
        {
          'invoice_id': widget.invoiceId,
          'reason': _reason,
          'issue_date': _date,
          'notes': _notes.text.trim(),
          'items': [for (final l in _items) l.toJson()..remove('discount_pct')],
        },
      );
      if (!mounted) return;
      final id = int.tryParse('${data['credit_note_id'] ?? ''}');
      if (id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => CreditNoteDetailScreen(id: id)),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = DocTotals(_items, roundOff: false);
    final bill = _bill;
    return Scaffold(
      appBar: AppBar(title: Text(t('New credit note'))),
      bottomNavigationBar: _loading || bill == null
          ? null
          : SaveBar(
              label: t('Save credit note · {amount}', {
                'amount': inr(totals.total),
              }),
              busy: _saving,
              onPressed: _save,
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : bill == null
          ? ErrorRetry(
              _error ?? t('Could not load the bill.'),
              onRetry: () {
                setState(() => _loading = true);
                _load();
              },
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                FormError(_error),
                FormSection(
                  children: [
                    InfoRow(
                      t('Bill'),
                      '${bill['number'] ?? ''} · ${inr(bill['total'])}',
                    ),
                    InfoRow(
                      t('Customer'),
                      '${bill['client_name'] ?? t('Walk-in Customer')}',
                    ),
                    ChoiceInput<String>(
                      t('Reason'),
                      _reason,
                      creditReasons(),
                      onChanged: (v) => setState(() => _reason = v ?? _reason),
                    ),
                    DateInput(
                      t('Credit note date'),
                      _date,
                      onChanged: (d) => setState(() => _date = d),
                    ),
                  ],
                ),
                LineItemsEditor(
                  title: t('Items to credit'),
                  items: _items,
                  withDiscount: false,
                  onChanged: () => setState(() {}),
                ),
                TotalsBlock(totals),
                FormSection(
                  title: t('Notes'),
                  children: [TextInput(t('Notes'), _notes, maxLines: 3)],
                ),
              ],
            ),
    );
  }
}
