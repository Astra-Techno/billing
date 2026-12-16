import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/line_item.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/form_bits.dart';
import '../bill_detail_screen.dart';
import '../customer_picker.dart';

/// The kinds of invoice the server takes, with the words to show.
List<(String, String)> invoiceTypes() => [
  ('tax_invoice', t('Tax invoice')),
  ('bill_of_supply', t('Bill of supply')),
  ('retail', t('Retail invoice')),
  ('export', t('Export invoice')),
  ('proforma', t('Proforma invoice')),
];

/// How an invoice form starts.
enum InvoiceFormMode { create, edit }

/// The full invoice form, as on the web: customer, type, dates, place of
/// supply, items with HSN, GST and discount, a bill discount, notes, terms
/// and repeating bills. Also changes a saved bill.
class InvoiceFormScreen extends StatefulWidget {
  const InvoiceFormScreen({
    super.key,
    this.id,
    this.mode = InvoiceFormMode.create,
    this.client,
    this.prefill,
  });

  /// The bill to change.
  final int? id;
  final InvoiceFormMode mode;

  /// A customer to start with, e.g. when opened from their page.
  final Map<String, dynamic>? client;

  /// Items and notes to start with, e.g. from a delivery challan.
  final ({List<LineItem> items, String notes})? prefill;

  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> {
  Map<String, dynamic>? _client;
  String _type = 'tax_invoice';
  String _issue = today();
  String _due = ymd(DateTime.now().add(const Duration(days: 30)));
  int? _placeOfSupply;
  final _items = <LineItem>[];
  String _discountType = 'percent';
  final _discount = TextEditingController();
  final _notes = TextEditingController();
  final _terms = TextEditingController();
  bool _recurring = false;
  final _recurEvery = TextEditingController(text: '1');
  String _recurPeriod = 'month';
  String _recurEnds = '';
  String? _number;
  String? _status;

  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.mode == InvoiceFormMode.edit;

  @override
  void initState() {
    super.initState();
    if (widget.client != null) _setClient(widget.client!, quiet: true);
    final p = widget.prefill;
    if (p != null) {
      _items.addAll(p.items);
      _notes.text = p.notes;
    }
    if (widget.id != null) _load();
  }

  @override
  void dispose() {
    _discount.dispose();
    _notes.dispose();
    _terms.dispose();
    _recurEvery.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        api.item('Invoice', {'id': widget.id}),
        api
            .list('Invoice:items', {'invoice_id': widget.id})
            .then((r) => r.rows),
      ]);
      final inv = results[0] as Map<String, dynamic>;
      final rows = results[1] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        if (inv['client_id'] != null) {
          _client = {
            'id': inv['client_id'],
            'name': inv['client_name'],
            'mobile': inv['client_mobile'],
          };
        }
        _type = '${inv['invoice_type'] ?? 'tax_invoice'}';
        _placeOfSupply = int.tryParse('${inv['place_of_supply'] ?? ''}');
        _discountType = inv['discount_type'] == 'amount' ? 'amount' : 'percent';
        final dv = toNum(inv['discount_value']);
        _discount.text = dv > 0 ? plainNumber(dv) : '';
        _notes.text = '${inv['notes'] ?? ''}';
        _terms.text = '${inv['terms'] ?? ''}';
        _recurring = toNum(inv['is_recurring']) > 0;
        _recurEvery.text = '${inv['recur_every'] ?? 1}';
        _recurPeriod = '${inv['recur_period'] ?? 'month'}';
        _recurEnds = '${inv['recur_ends_at'] ?? ''}';
        if (_editing) {
          _issue = '${inv['issue_date'] ?? _issue}';
          _due = '${inv['due_date'] ?? _due}';
          _number = inv['number']?.toString();
          _status = '${inv['status'] ?? ''}';
        }
        _items
          ..clear()
          ..addAll(rows.map(LineItem.fromRow));
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  /// Uses the customer's state and days to pay, read from their record.
  Future<void> _setClient(Map<String, dynamic> c, {bool quiet = false}) async {
    setState(() => _client = c);
    try {
      final full = await SessionScope.read(context).api
          .item('Client', {'id': c['id']});
      if (!mounted || _client?['id'] != c['id']) return;
      setState(() {
        final state = int.tryParse('${full['state_id'] ?? ''}');
        if (state != null) _placeOfSupply = state;
        final days = int.tryParse('${full['credit_days'] ?? ''}');
        if (days != null && !_editing) {
          final issue = DateTime.tryParse(_issue) ?? DateTime.now();
          _due = ymd(issue.add(Duration(days: days)));
        }
      });
    } on ApiException catch (_) {
      // The form still works without these defaults.
    }
  }

  Future<void> _pickClient() async {
    final pick = await Navigator.of(context).push<CustomerPick>(
      MaterialPageRoute(builder: (_) => const CustomerPicker()),
    );
    if (pick != null) await _setClient(pick.client);
  }

  DocTotals get _totals => DocTotals(
    _items,
    discountType: _discountType,
    discountValue: parseAmount(_discount.text),
  );

  Map<String, dynamic> payload() => {
    if (_editing) 'id': widget.id,
    'client_id': _client?['id'],
    'invoice_type': _type,
    'issue_date': _issue,
    'due_date': _due,
    'place_of_supply': _placeOfSupply,
    'discount_type': _discountType,
    'discount_value': parseAmount(_discount.text),
    'notes': _notes.text.trim(),
    'terms': _terms.text.trim(),
    'is_recurring': _recurring,
    if (_recurring) ...{
      'recur_every': int.tryParse(_recurEvery.text.trim()) ?? 1,
      'recur_period': _recurPeriod,
      'recur_ends_at': _recurEnds,
    },
    'items': [for (final l in _items) l.toJson()],
  };

  Future<void> _save() async {
    if (_items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    if (_due.compareTo(_issue) < 0) {
      setState(() => _error = t('The due date is before the bill date.'));
      return;
    }
    if (_editing && _status != null && _status != 'draft') {
      final ok = await confirm(
        context,
        title: t('Change a bill that was already sent?'),
        body: t(
          'The customer may already have this bill. The change is kept in '
          'the bill history, and stock is worked out again.',
        ),
        action: t('Save changes'),
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final data = await SessionScope.read(context).api
          .task('Invoice', _editing ? 'update' : 'create', payload());
      notifyBillsChanged();
      final id = _editing
          ? widget.id!
          : int.tryParse('${data['invoice_id'] ?? ''}');
      if (!mounted) return;
      if (_editing || id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => BillDetailScreen(id: id)),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String get _title => switch (widget.mode) {
    InvoiceFormMode.edit => t('Change bill {number}', {
      'number': _number ?? t('draft'),
    }),
    InvoiceFormMode.create => t('New invoice'),
  };

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(
              label: _editing
                  ? t('Save changes')
                  : t('Save bill · {amount}', {'amount': inr(totals.total)}),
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
                    InkWell(
                      key: const Key('invoice-customer'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: _pickClient,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: t('Customer'),
                          suffixIcon: _client == null
                              ? const Icon(Icons.chevron_right_rounded)
                              : IconButton(
                                  tooltip: t('Walk-in customer'),
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () =>
                                      setState(() => _client = null),
                                ),
                        ),
                        child: Text(
                          _client == null
                              ? t('Walk-in customer')
                              : '${_client!['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    ChoiceInput<String>(
                      t('Bill type'),
                      _type,
                      invoiceTypes(),
                      onChanged: (v) => setState(() => _type = v ?? _type),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DateInput(
                            t('Bill date'),
                            _issue,
                            onChanged: (d) => setState(() => _issue = d),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DateInput(
                            t('Due date'),
                            _due,
                            onChanged: (d) => setState(() => _due = d),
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
                FormSection(
                  title: t('Bill discount'),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextInput(
                            t('Discount'),
                            _discount,
                            keyboard: moneyKeyboard,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'percent', label: Text('%')),
                            ButtonSegment(value: 'amount', label: Text('₹')),
                          ],
                          selected: {_discountType},
                          onSelectionChanged: (s) =>
                              setState(() => _discountType = s.first),
                        ),
                      ],
                    ),
                  ],
                ),
                TotalsBlock(totals),
                FormSection(
                  title: t('Notes and terms'),
                  children: [
                    TextInput(t('Notes for the customer'), _notes, maxLines: 3),
                    TextInput(t('Terms and conditions'), _terms, maxLines: 3),
                  ],
                ),
                FormSection(
                  title: t('Repeat this bill'),
                  children: [
                    SwitchInput(
                      t('Make this bill again on its own'),
                      _recurring,
                      onChanged: (v) => setState(() => _recurring = v),
                    ),
                    if (_recurring) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextInput(
                              t('Every'),
                              _recurEvery,
                              keyboard: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ChoiceInput<String>(
                              t('Period'),
                              _recurPeriod,
                              [
                                ('day', t('days')),
                                ('week', t('weeks')),
                                ('month', t('months')),
                                ('year', t('years')),
                              ],
                              onChanged: (v) => setState(
                                () => _recurPeriod = v ?? _recurPeriod,
                              ),
                            ),
                          ),
                        ],
                      ),
                      DateInput(
                        t('Stop after (optional)'),
                        _recurEnds,
                        allowEmpty: true,
                        onChanged: (d) => setState(() => _recurEnds = d),
                      ),
                    ],
                  ],
                ),
                if (_editing && _status != null && _status != 'draft')
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      t('Payments already recorded stay on the bill.'),
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Opens the full invoice form. Returns true when a change was saved.
Future<bool?> openInvoiceForm(
  BuildContext context, {
  int? id,
  InvoiceFormMode mode = InvoiceFormMode.create,
  Map<String, dynamic>? client,
}) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    builder: (_) => InvoiceFormScreen(id: id, mode: mode, client: client),
  ),
);
