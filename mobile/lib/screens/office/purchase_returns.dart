import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/line_item.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import 'doc_list.dart';
import 'purchases.dart';

/// The reasons the server takes for sending goods back to a supplier.
List<(String, String)> returnReasons() => [
  ('defective', t('Damaged or faulty')),
  ('expired', t('Expired')),
  ('excess', t('Sent too many')),
  ('wrong_item', t('Wrong item')),
  ('other', t('Other')),
];

String returnReason(Object? r) =>
    returnReasons().firstWhere((e) => e.$1 == r, orElse: () => ('', '$r')).$2;

/// Goods sent back to suppliers, as on the web Purchase returns page.
class PurchaseReturnsScreen extends StatelessWidget {
  const PurchaseReturnsScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Purchase returns'),
    query: 'PurchaseReturn',
    sortBy: 'pr.created_at',
    searchHint: t('Return number, bill number or supplier'),
    filters: [
      (null, t('All')),
      ('draft', t('Draft')),
      ('issued', t('Issued')),
      ('adjusted', t('Adjusted')),
    ],
    emptyText: t('No purchase returns yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['supplier_name'] ?? ''}',
        if ('${r['pi_number'] ?? ''}'.isNotEmpty)
          t('bill {number}', {'number': r['pi_number']}),
        shortDate(r['return_date']),
      ].join(' · '),
      amount: toNum(r['total']),
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseReturnDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New return'),
    add: (context) async {
      final pi = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(builder: (_) => const PickPurchaseScreen()),
      );
      if (pi == null || !context.mounted) return null;
      return Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              PurchaseReturnFormScreen(purchaseId: int.parse('${pi['id']}')),
        ),
      );
    },
  );
}

/// Picks the purchase bill a return is for. Only saved bills can have one.
class PickPurchaseScreen extends StatefulWidget {
  const PickPurchaseScreen({super.key});

  @override
  State<PickPurchaseScreen> createState() => _PickPurchaseState();
}

class _PickPurchaseState extends State<PickPurchaseScreen> {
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
      final res = await SessionScope.read(context).api.list('PurchaseInvoice', {
        'limit': 50,
        'sort_by': 'pi.created_at',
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
    appBar: AppBar(title: Text(t('Which purchase is it from?'))),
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
              hintText: t('Bill number, supplier or amount'),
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
              ? EmptyNote(t('No saved purchase bill found.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    Card(
                      child: Column(
                        children: [
                          for (final r in _rows)
                            ListTile(
                              key: Key('pick-purchase-${r['id']}'),
                              onTap: () => Navigator.of(context).pop(r),
                              title: Text(
                                '${r['number'] ?? ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  '${r['supplier_name'] ?? ''}',
                                  shortDate(r['invoice_date']),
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

/// One purchase return: issue it (stock goes out), then take it off what
/// the shop owes on the purchase bill.
class PurchaseReturnDetailScreen extends StatefulWidget {
  const PurchaseReturnDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<PurchaseReturnDetailScreen> createState() => _ReturnDetailState();
}

class _ReturnDetailState extends State<PurchaseReturnDetailScreen> {
  Map<String, dynamic>? _pr;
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
        api.item('PurchaseReturn', {'id': widget.id}),
        api
            .list('PurchaseReturn:items', {'pr_id': widget.id})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _pr = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _issue() async {
    final ok = await confirm(
      context,
      title: t('Send this return?'),
      body: t(
        'The items are taken out of stock and the return can no longer '
        'be changed.',
      ),
      action: t('Send return'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseReturn', 'issue', {
      'id': widget.id,
    }, done: t('Return sent and stock updated'));
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _adjust() async {
    final ok = await confirm(
      context,
      title: t('Take this off purchase {number}?', {
        'number': _pr?['pi_number'] ?? '',
      }),
      body: t('{amount} comes off what you still owe the supplier.', {
        'amount': inr(_pr?['total']),
      }),
      action: t('Take it off'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseReturn', 'adjust', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(
      context,
      t('Done. {amount} still to pay on the purchase.', {
        'amount': inr(data['invoice_balance'] ?? 0),
      }),
    );
    await _load();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this return?'),
      body: t('The draft is removed for good. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseReturn', 'delete', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(context, t('Return deleted'));
    nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final pr = _pr;
    final status = '${pr?['status'] ?? ''}';
    final piId = int.tryParse('${pr?['pi_id'] ?? ''}');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          pr == null ? t('Purchase return') : '${pr['number'] ?? ''}',
        ),
        actions: [
          if (pr != null && status == 'draft')
            IconButton(
              key: const Key('return-delete'),
              tooltip: t('Delete'),
              onPressed: _acting ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: pr == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: '${pr['supplier_name'] ?? ''}',
                    mobile: pr['supplier_mobile']?.toString(),
                    amount: toNum(pr['total']),
                    status: status,
                    lines: [
                      [
                        returnReason(pr['reason']),
                        t('Dated {date}', {
                          'date': shortDate(pr['return_date']),
                        }),
                      ].join(' · '),
                    ],
                  ),
                  if (piId != null)
                    Card(
                      child: ListTile(
                        key: const Key('return-purchase'),
                        leading: const Icon(
                          Icons.receipt_long_outlined,
                          color: AppColors.primary,
                        ),
                        title: Text(
                          t('Purchase {number}', {
                            'number': pr['pi_number'] ?? '',
                          }),
                        ),
                        subtitle: Text(inr(pr['pi_total'])),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PurchaseDetailScreen(id: piId),
                          ),
                        ),
                      ),
                    ),
                  ItemsCard(_items),
                  FormSection(
                    children: [
                      InfoRow(t('Subtotal'), inr(pr['subtotal'])),
                      InfoRow(t('GST'), inr(pr['tax_total'])),
                      InfoRow(t('Total'), inr(pr['total']), bold: true),
                    ],
                  ),
                  if ('${pr['notes'] ?? ''}'.isNotEmpty)
                    FormSection(
                      title: t('Notes'),
                      children: [Text('${pr['notes']}')],
                    ),
                ],
              ),
            ),
      bottomNavigationBar:
          pr == null || (status != 'draft' && status != 'issued')
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  key: const Key('return-next'),
                  onPressed: _acting
                      ? null
                      : (status == 'draft' ? _issue : _adjust),
                  child: Text(
                    status == 'draft'
                        ? t('Send return')
                        : t('Take off the purchase'),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Makes a return against one purchase bill, starting from its items.
class PurchaseReturnFormScreen extends StatefulWidget {
  const PurchaseReturnFormScreen({super.key, required this.purchaseId});

  final int purchaseId;

  @override
  State<PurchaseReturnFormScreen> createState() => _ReturnFormState();
}

class _ReturnFormState extends State<PurchaseReturnFormScreen> {
  Map<String, dynamic>? _pi;
  final _items = <LineItem>[];
  String _reason = 'defective';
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
        api.item('PurchaseInvoice', {'id': widget.purchaseId}),
        api
            .list('PurchaseInvoice:items', {'pi_id': widget.purchaseId})
            .then((r) => r.rows),
      ]);
      _pi = results[0] as Map<String, dynamic>;
      for (final r in results[1] as List<Map<String, dynamic>>) {
        // Return lines have no discount, so it is taken into the price.
        final l = LineItem.fromRow(r);
        if (l.discountPct > 0) {
          l.unitPrice =
              (l.unitPrice * (1 - l.discountPct / 100) * 100).roundToDouble() /
              100;
          l.discountPct = 0;
        }
        _items.add(l);
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    final billTotal = toNum(_pi?['total']);
    final total = DocTotals(_items).total;
    if (billTotal > 0 && total > billTotal + 0.5) {
      setState(
        () => _error = t(
          'The return comes to {amount}, which is more than the purchase.',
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
      final data = await SessionScope.read(context).api
          .task('PurchaseReturn', 'create', {
            'pi_id': widget.purchaseId,
            'reason': _reason,
            'return_date': _date,
            'notes': _notes.text.trim(),
            'items': [
              for (final l in _items)
                l.toJson(withBatch: true)..remove('discount_pct'),
            ],
          });
      if (!mounted) return;
      final id = int.tryParse('${data['id'] ?? ''}');
      if (id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => PurchaseReturnDetailScreen(id: id)),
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
    final totals = DocTotals(_items);
    final pi = _pi;
    return Scaffold(
      appBar: AppBar(title: Text(t('Return to supplier'))),
      bottomNavigationBar: _loading || pi == null
          ? null
          : SaveBar(
              label: t('Save return · {amount}', {'amount': inr(totals.total)}),
              busy: _saving,
              onPressed: _save,
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : pi == null
          ? ErrorRetry(
              _error ?? t('Could not load the purchase.'),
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
                      t('Purchase'),
                      '${pi['number'] ?? ''} · ${inr(pi['total'])}',
                    ),
                    InfoRow(t('Supplier'), '${pi['supplier_name'] ?? ''}'),
                    ChoiceInput<String>(
                      t('Reason'),
                      _reason,
                      returnReasons(),
                      onChanged: (v) => setState(() => _reason = v ?? _reason),
                    ),
                    DateInput(
                      t('Return date'),
                      _date,
                      onChanged: (d) => setState(() => _date = d),
                    ),
                  ],
                ),
                LineItemsEditor(
                  title: t('Items going back'),
                  items: _items,
                  buying: true,
                  withDiscount: false,
                  withBatch: true,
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
