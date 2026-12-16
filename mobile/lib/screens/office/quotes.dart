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

/// The shop's quotes and proforma invoices, as on the web Quotes page.
class QuotesScreen extends StatelessWidget {
  const QuotesScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Quotes'),
    query: 'Quote',
    sortBy: 'q.created_at',
    searchHint: t('Quote number, customer or amount'),
    filters: [
      (null, t('All')),
      ('draft', t('Draft')),
      ('sent', t('Sent')),
      ('accepted', t('Accepted')),
      ('declined', t('Declined')),
      ('converted', t('Billed')),
    ],
    emptyText: t('No quotes yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['client_name'] ?? ''}',
        shortDate(r['issue_date']),
        if (r['type'] == 'proforma') t('Proforma'),
      ].join(' · '),
      amount: toNum(r['total']),
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuoteDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New quote'),
    add: (context) =>
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const QuoteFormScreen())),
  );
}

/// One quote, with what can be done next: send, accept, decline, turn it
/// into a bill, change it or delete it.
class QuoteDetailScreen extends StatefulWidget {
  const QuoteDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<QuoteDetailScreen> createState() => _QuoteDetailScreenState();
}

class _QuoteDetailScreenState extends State<QuoteDetailScreen> {
  Map<String, dynamic>? _quote;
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
        api.item('Quote', {'id': widget.id}),
        api.list('Quote:items', {'quote_id': widget.id}).then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _quote = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(String method, String done) async {
    setState(() => _acting = true);
    final data = await runTask(context, 'Quote', method, {
      'id': widget.id,
    }, done: done);
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _convert() async {
    final ok = await confirm(
      context,
      title: t('Make a bill from this quote?'),
      body: t(
        'A new invoice is made with the same items and prices, dated '
        'today. The quote is marked as billed.',
      ),
      action: t('Make bill'),
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'Quote', 'convertToInvoice', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    notifyBillsChanged();
    final id = int.tryParse('${data['invoice_id'] ?? ''}');
    if (id == null) {
      await _load();
      return;
    }
    showMessage(context, t('Bill made from the quote'));
    nav.pushReplacement(
      MaterialPageRoute(builder: (_) => BillDetailScreen(id: id)),
    );
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => QuoteFormScreen(id: widget.id)),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this quote?'),
      body: t('The quote is removed for good. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'Quote', 'delete', {'id': widget.id});
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(context, t('Quote deleted'));
    nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final q = _quote;
    final status = '${q?['status'] ?? ''}';
    return Scaffold(
      appBar: AppBar(
        title: Text(q == null ? t('Quote') : '${q['number'] ?? t('Quote')}'),
        actions: [
          if (q != null && status == 'draft')
            PopupMenuButton<String>(
              key: const Key('quote-menu'),
              enabled: !_acting,
              onSelected: (v) => v == 'edit' ? _edit() : _delete(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(t('Edit quote'))),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    t('Delete'),
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: q == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: '${q['client_name'] ?? ''}',
                    mobile: q['client_mobile']?.toString(),
                    amount: toNum(q['total']),
                    status: status,
                    lines: [
                      [
                        if (q['type'] == 'proforma') t('Proforma invoice'),
                        t('Dated {date}', {'date': shortDate(q['issue_date'])}),
                        t('valid till {date}', {
                          'date': shortDate(q['valid_until']),
                        }),
                      ].join(' · '),
                    ],
                  ),
                  ItemsCard(_items),
                  FormSection(
                    children: [
                      InfoRow(t('Subtotal'), inr(q['subtotal'])),
                      if (toNum(q['discount']) > 0)
                        InfoRow(t('Discount'), '− ${inr(q['discount'])}'),
                      InfoRow(t('GST'), inr(q['tax_total'])),
                      InfoRow(t('Total'), inr(q['total']), bold: true),
                    ],
                  ),
                  if ('${q['notes'] ?? ''}'.isNotEmpty ||
                      '${q['terms'] ?? ''}'.isNotEmpty)
                    FormSection(
                      title: t('Notes and terms'),
                      children: [
                        if ('${q['notes'] ?? ''}'.isNotEmpty)
                          Text('${q['notes']}'),
                        if ('${q['terms'] ?? ''}'.isNotEmpty)
                          Text(
                            '${q['terms']}',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                      ],
                    ),
                ],
              ),
            ),
      bottomNavigationBar: q == null ? null : _actions(status),
    );
  }

  Widget? _actions(String status) {
    final buttons = <Widget>[
      if (status == 'draft')
        OutlinedButton(
          key: const Key('quote-sent'),
          onPressed: _acting
              ? null
              : () => _run('markSent', t('Quote marked as sent')),
          child: Text(t('Mark sent')),
        ),
      if (status == 'draft' || status == 'sent' || status == 'expired') ...[
        OutlinedButton(
          key: const Key('quote-accept'),
          onPressed: _acting
              ? null
              : () => _run('accept', t('Quote marked as accepted')),
          child: Text(t('Accepted')),
        ),
        OutlinedButton(
          key: const Key('quote-decline'),
          onPressed: _acting
              ? null
              : () => _run('decline', t('Quote marked as declined')),
          child: Text(t('Declined')),
        ),
      ],
      if (status != 'converted' && status != 'declined')
        FilledButton.icon(
          key: const Key('quote-convert'),
          onPressed: _acting ? null : _convert,
          icon: const Icon(Icons.receipt_long_rounded),
          label: Text(t('Make bill')),
        ),
    ];
    if (buttons.isEmpty) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
      ),
    );
  }
}

/// Makes a new quote or changes a draft one: customer, quote or proforma,
/// dates, place of supply, items with discount, notes and terms.
class QuoteFormScreen extends StatefulWidget {
  const QuoteFormScreen({super.key, this.id});

  final int? id;

  @override
  State<QuoteFormScreen> createState() => _QuoteFormScreenState();
}

class _QuoteFormScreenState extends State<QuoteFormScreen> {
  Map<String, dynamic>? _client;
  String _type = 'quote';
  String _issue = today();
  String _valid = ymd(DateTime.now().add(const Duration(days: 30)));
  int? _placeOfSupply;
  final _items = <LineItem>[];
  final _notes = TextEditingController();
  final _terms = TextEditingController();
  String? _number;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    _terms.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _loading = true);
    try {
      final results = await Future.wait<Object>([
        api.item('Quote', {'id': widget.id}),
        api.list('Quote:items', {'quote_id': widget.id}).then((r) => r.rows),
      ]);
      final q = results[0] as Map<String, dynamic>;
      final rows = results[1] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        _client = {
          'id': q['client_id'],
          'name': q['client_name'],
          'mobile': q['client_mobile'],
        };
        _type = q['type'] == 'proforma' ? 'proforma' : 'quote';
        _issue = '${q['issue_date'] ?? _issue}';
        _valid = '${q['valid_until'] ?? _valid}';
        _placeOfSupply = int.tryParse('${q['place_of_supply'] ?? ''}');
        _notes.text = '${q['notes'] ?? ''}';
        _terms.text = '${q['terms'] ?? ''}';
        _number = q['number']?.toString();
        _items
          ..clear()
          ..addAll(rows.map(LineItem.fromRow));
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setClient(Map<String, dynamic> c) async {
    setState(() => _client = c);
    try {
      final full = await SessionScope.read(context).api
          .item('Client', {'id': c['id']});
      if (!mounted || _client?['id'] != c['id']) return;
      final state = int.tryParse('${full['state_id'] ?? ''}');
      if (state != null) setState(() => _placeOfSupply = state);
    } on ApiException catch (_) {
      // The form still works without the customer's state.
    }
  }

  Future<void> _save() async {
    if (_client == null) {
      setState(() => _error = t('Pick a customer for the quote.'));
      return;
    }
    if (_items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    if (_valid.compareTo(_issue) < 0) {
      setState(
        () => _error = t('The valid till date is before the quote date.'),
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
          .task('Quote', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.id,
            'client_id': _client!['id'],
            'type': _type,
            'issue_date': _issue,
            'valid_until': _valid,
            'place_of_supply': _placeOfSupply,
            'notes': _notes.text.trim(),
            'terms': _terms.text.trim(),
            'items': [for (final l in _items) l.toJson()],
          });
      if (!mounted) return;
      final id = int.tryParse('${data['quote_id'] ?? data['id'] ?? ''}');
      if (_editing || id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => QuoteDetailScreen(id: id)),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? t('Change quote {number}', {'number': _number ?? ''})
              : t('New quote'),
        ),
      ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(
              label: t('Save quote · {amount}', {'amount': inr(totals.total)}),
              busy: _saving,
              onPressed: _save,
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                FormError(_error),
                FormSection(
                  children: [
                    CustomerField(client: _client, onPicked: _setClient),
                    ChoiceInput<String>(t('Kind'), _type, [
                      ('quote', t('Quote')),
                      ('proforma', t('Proforma invoice')),
                    ], onChanged: (v) => setState(() => _type = v ?? _type)),
                    Row(
                      children: [
                        Expanded(
                          child: DateInput(
                            t('Quote date'),
                            _issue,
                            onChanged: (d) => setState(() => _issue = d),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DateInput(
                            t('Valid till'),
                            _valid,
                            onChanged: (d) => setState(() => _valid = d),
                          ),
                        ),
                      ],
                    ),
                    StateInput(
                      t('Place of supply'),
                      _placeOfSupply,
                      onChanged: (v) => setState(() => _placeOfSupply = v),
                    ),
                  ],
                ),
                LineItemsEditor(
                  items: _items,
                  onChanged: () => setState(() {}),
                ),
                TotalsBlock(totals),
                FormSection(
                  title: t('Notes and terms'),
                  children: [
                    TextInput(t('Notes for the customer'), _notes, maxLines: 3),
                    TextInput(t('Terms and conditions'), _terms, maxLines: 3),
                  ],
                ),
              ],
            ),
    );
  }
}
