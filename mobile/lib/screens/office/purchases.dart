import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/line_item.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../payment_sheet.dart' show paymentMethods;
import 'doc_list.dart';
import 'purchase_returns.dart';

/// The shop's places (shops and godowns) for a purchase form, and the one
/// stock goes to unless another is picked.
Future<({List<(int, String)> places, int? defaultId})> loadPlaces(
  ApiClient api,
) async {
  final data = await api.task('Inventory', 'overview', {});
  final places = <(int, String)>[
    for (final l in (data['locations'] as List? ?? const []))
      if (l is Map &&
          int.tryParse('${l['id']}') != null &&
          '${l['active'] ?? 1}' != '0')
        (int.parse('${l['id']}'), '${l['name'] ?? ''}'),
  ];
  return (
    places: places,
    defaultId: int.tryParse('${data['defaultId'] ?? ''}'),
  );
}

/// Bills from suppliers, as on the web Purchases page.
class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Purchase bills'),
    query: 'PurchaseInvoice',
    sortBy: 'pi.created_at',
    searchHint: t('Bill number, supplier or amount'),
    filters: [
      (null, t('All')),
      ('draft', t('Draft')),
      ('recorded', t('Unpaid')),
      ('partial', t('Part paid')),
      ('paid', t('Paid')),
      ('cancelled', t('Cancelled')),
    ],
    emptyText: t('No purchase bills yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['supplier_name'] ?? ''}',
        if ('${r['supplier_inv_no'] ?? ''}'.isNotEmpty)
          '${r['supplier_inv_no']}',
        shortDate(r['invoice_date']),
      ].join(' · '),
      amount: toNum(r['total']),
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New purchase'),
    add: (context) => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PurchaseFormScreen())),
  );
}

/// One purchase bill: its items and payments, and the next step.
class PurchaseDetailScreen extends StatefulWidget {
  const PurchaseDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<PurchaseDetailScreen> createState() => _PurchaseDetailState();
}

class _PurchaseDetailState extends State<PurchaseDetailScreen> {
  Map<String, dynamic>? _pi;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _payments = [];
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
        api.item('PurchaseInvoice', {'id': widget.id}),
        api
            .list('PurchaseInvoice:items', {'pi_id': widget.id})
            .then((r) => r.rows),
        api
            .list('PurchaseInvoice:payments', {'pi_id': widget.id})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _pi = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
        _payments = results[2] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _record() async {
    final ok = await confirm(
      context,
      title: t('Save this purchase and add the stock?'),
      body: t(
        'The items are added to stock and the bill can no longer be '
        'changed.',
      ),
      action: t('Save and add stock'),
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseInvoice', 'record', {
      'id': widget.id,
    }, done: t('Purchase saved and stock added'));
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _pay() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => SupplierPaySheet(purchase: _pi!),
    );
    if (saved == true && mounted) {
      showMessage(context, t('Payment saved'));
      await _load();
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PurchaseFormScreen(id: widget.id)),
    );
    if (saved == true) await _load();
  }

  Future<void> _cancel() async {
    final recorded = _pi?['status'] != 'draft';
    final ok = await confirm(
      context,
      title: t('Cancel this purchase bill?'),
      body: recorded
          ? t(
              'The bill stays in your records as cancelled and its items '
              'are taken out of stock again. This cannot be undone.',
            )
          : t('The bill stays in your records as cancelled.'),
      action: t('Cancel bill'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseInvoice', 'cancel', {
      'id': widget.id,
    }, done: t('Purchase bill cancelled'));
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this purchase bill?'),
      body: t('The draft is removed for good. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseInvoice', 'delete', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(context, t('Purchase bill deleted'));
    nav.pop(true);
  }

  Future<void> _return() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseReturnFormScreen(purchaseId: widget.id),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final pi = _pi;
    final status = '${pi?['status'] ?? ''}';
    final due = toNum(pi?['amount_due']);
    return Scaffold(
      appBar: AppBar(
        title: Text(pi == null ? t('Purchase bill') : '${pi['number'] ?? ''}'),
        actions: [
          if (pi != null && status != 'cancelled')
            PopupMenuButton<String>(
              key: const Key('purchase-menu'),
              enabled: !_acting,
              onSelected: (v) => switch (v) {
                'edit' => _edit(),
                'return' => _return(),
                'cancel' => _cancel(),
                'delete' => _delete(),
                _ => null,
              },
              itemBuilder: (_) => [
                if (status == 'draft')
                  PopupMenuItem(value: 'edit', child: Text(t('Edit bill'))),
                if (status != 'draft')
                  PopupMenuItem(
                    value: 'return',
                    child: Text(t('Return items to supplier')),
                  ),
                PopupMenuItem(value: 'cancel', child: Text(t('Cancel bill'))),
                if (status == 'draft')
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
      body: pi == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: '${pi['supplier_name'] ?? ''}',
                    mobile: pi['supplier_mobile']?.toString(),
                    amount: toNum(pi['total']),
                    status: status,
                    lines: [
                      [
                        if ('${pi['supplier_inv_no'] ?? ''}'.isNotEmpty)
                          t('Their bill {number}', {
                            'number': pi['supplier_inv_no'],
                          }),
                        t('Dated {date}', {
                          'date': shortDate(pi['invoice_date']),
                        }),
                        if ('${pi['location_name'] ?? ''}'.isNotEmpty)
                          '${pi['location_name']}',
                      ].join(' · '),
                      if (status == 'recorded' || status == 'partial')
                        t('{due} still to pay', {'due': inr(due)}),
                    ],
                  ),
                  ItemsCard(_items),
                  FormSection(
                    children: [
                      InfoRow(t('Subtotal'), inr(pi['subtotal'])),
                      InfoRow(t('GST'), inr(pi['tax_total'])),
                      if (toNum(pi['round_off']) != 0)
                        InfoRow(t('Round off'), inr(pi['round_off'])),
                      InfoRow(t('Total'), inr(pi['total']), bold: true),
                    ],
                  ),
                  if (_payments.isNotEmpty)
                    FormSection(
                      title: t('Payments made'),
                      children: [
                        for (final p in _payments)
                          InfoRow(
                            [
                              shortDate(p['payment_date']),
                              _methodWords(p['method']),
                            ].join(' · '),
                            inr(p['amount']),
                          ),
                      ],
                    ),
                  if ('${pi['notes'] ?? ''}'.isNotEmpty)
                    FormSection(
                      title: t('Notes'),
                      children: [Text('${pi['notes']}')],
                    ),
                ],
              ),
            ),
      bottomNavigationBar: pi == null ? null : _actions(status, due),
    );
  }

  Widget? _actions(String status, double due) {
    final Widget button;
    if (status == 'draft') {
      button = FilledButton(
        key: const Key('purchase-record'),
        onPressed: _acting ? null : _record,
        child: Text(t('Save and add stock')),
      );
    } else if ((status == 'recorded' || status == 'partial') && due > 0) {
      button = FilledButton(
        key: const Key('purchase-pay'),
        onPressed: _acting ? null : _pay,
        child: Text(t('Record payment')),
      );
    } else {
      return null;
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: button,
      ),
    );
  }
}

String _methodWords(Object? m) {
  for (final (key, label, _) in paymentMethods) {
    if (key == m) return t(label);
  }
  return '${m ?? ''}'.toUpperCase();
}

/// Records money the shop paid a supplier against a purchase bill. This
/// only keeps the record; it does not send any money.
class SupplierPaySheet extends StatefulWidget {
  const SupplierPaySheet({super.key, required this.purchase});

  final Map<String, dynamic> purchase;

  @override
  State<SupplierPaySheet> createState() => _SupplierPaySheetState();
}

class _SupplierPaySheetState extends State<SupplierPaySheet> {
  late final _amount = TextEditingController(
    text: plainNumber(toNum(widget.purchase['amount_due'])),
  );
  final _reference = TextEditingController();
  String _method = 'cash';
  String _date = today();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    final due = toNum(widget.purchase['amount_due']);
    if (amount <= 0) {
      setState(() => _error = t('Enter the amount paid.'));
      return;
    }
    if (amount > due + 0.01) {
      setState(
        () => _error = t('That is more than the {amount} still to pay.', {
          'amount': inr(due),
        }),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('PurchaseInvoice', 'pay', {
        'id': widget.purchase['id'],
        'amount': amount,
        'method': _method,
        'payment_date': _date,
        'reference': _reference.text.trim(),
      });
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('Payment to {supplier}', {
            'supplier': widget.purchase['supplier_name'] ?? '',
          }),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        TextInput(
          t('Amount paid'),
          _amount,
          key: const Key('pay-amount'),
          keyboard: moneyKeyboard,
          prefix: '₹ ',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label, icon) in paymentMethods)
              ChoiceChip(
                avatar: Icon(icon, size: 18),
                label: Text(t(label)),
                selected: _method == key,
                onSelected: (_) => setState(() => _method = key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        DateInput(
          t('Paid on'),
          _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 10),
        TextInput(t('Reference (optional)'), _reference),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('pay-save'),
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Text(t('Save payment')),
        ),
      ],
    ),
  );
}

/// Makes or changes a draft purchase bill. With [orderId] it starts from a
/// purchase order's supplier and items.
class PurchaseFormScreen extends StatefulWidget {
  const PurchaseFormScreen({super.key, this.id, this.orderId});

  final int? id;
  final int? orderId;

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormState();
}

class _PurchaseFormState extends State<PurchaseFormScreen> {
  Map<String, dynamic>? _supplier;
  final _theirNumber = TextEditingController();
  String _date = today();
  String _due = '';
  int? _placeOfSupply;
  int? _location;
  List<(int, String)> _places = [];
  bool _reverseCharge = false;
  final _items = <LineItem>[];
  final _notes = TextEditingController();
  int? _orderId;
  String? _number;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    _orderId = widget.orderId;
    _load();
  }

  @override
  void dispose() {
    _theirNumber.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    try {
      try {
        final p = await loadPlaces(api);
        _places = p.places;
        _location = p.defaultId;
      } on ApiException catch (_) {
        // Without places the server uses the main shop.
      }
      if (_editing) {
        final results = await Future.wait<Object>([
          api.item('PurchaseInvoice', {'id': widget.id}),
          api
              .list('PurchaseInvoice:items', {'pi_id': widget.id})
              .then((r) => r.rows),
        ]);
        final pi = results[0] as Map<String, dynamic>;
        _supplier = {'id': pi['supplier_id'], 'name': pi['supplier_name']};
        _theirNumber.text = '${pi['supplier_inv_no'] ?? ''}';
        _date = '${pi['invoice_date'] ?? _date}';
        _due = '${pi['due_date'] ?? ''}';
        _placeOfSupply = int.tryParse('${pi['place_of_supply'] ?? ''}');
        _location = int.tryParse('${pi['location_id'] ?? ''}') ?? _location;
        _reverseCharge = toNum(pi['reverse_charge']) > 0;
        _notes.text = '${pi['notes'] ?? ''}';
        _orderId = int.tryParse('${pi['po_id'] ?? ''}');
        _number = pi['number']?.toString();
        _items.addAll(
          (results[1] as List<Map<String, dynamic>>).map(LineItem.fromRow),
        );
      } else if (_orderId != null) {
        final results = await Future.wait<Object>([
          api.item('PurchaseOrder', {'id': _orderId}),
          api
              .list('PurchaseOrder:items', {'po_id': _orderId})
              .then((r) => r.rows),
        ]);
        final po = results[0] as Map<String, dynamic>;
        _supplier = {'id': po['supplier_id'], 'name': po['supplier_name']};
        _location = int.tryParse('${po['location_id'] ?? ''}') ?? _location;
        _notes.text = t('Against order {number}', {
          'number': po['number'] ?? '',
        });
        _items.addAll(
          (results[1] as List<Map<String, dynamic>>).map(LineItem.fromRow),
        );
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setSupplier(Map<String, dynamic> c) async {
    setState(() => _supplier = c);
    try {
      final full = await SessionScope.read(context).api
          .item('Client', {'id': c['id']});
      if (!mounted || _supplier?['id'] != c['id']) return;
      final state = int.tryParse('${full['state_id'] ?? ''}');
      if (state != null) setState(() => _placeOfSupply = state);
    } on ApiException catch (_) {
      // The form still works without the supplier's state.
    }
  }

  Future<void> _save() async {
    if (_supplier == null) {
      setState(() => _error = t('Pick the supplier.'));
      return;
    }
    if (_items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    if (_due.isNotEmpty && _due.compareTo(_date) < 0) {
      setState(() => _error = t('The due date is before the bill date.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final data = await SessionScope.read(context).api
          .task('PurchaseInvoice', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.id,
            'supplier_id': _supplier!['id'],
            'po_id': ?_orderId,
            'supplier_inv_no': _theirNumber.text.trim(),
            'invoice_date': _date,
            if (_due.isNotEmpty) 'due_date': _due,
            'place_of_supply': _placeOfSupply,
            'location_id': ?_location,
            'reverse_charge': _reverseCharge,
            'notes': _notes.text.trim(),
            'items': [for (final l in _items) l.toJson(withBatch: true)],
          });
      if (!mounted) return;
      final id = int.tryParse('${data['id'] ?? ''}');
      if (_editing || id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => PurchaseDetailScreen(id: id)),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? t('Change purchase {number}', {'number': _number ?? ''})
              : t('New purchase'),
        ),
      ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(
              label: t('Save purchase · {amount}', {
                'amount': inr(totals.total),
              }),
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
                    CustomerField(
                      supplier: true,
                      client: _supplier,
                      onPicked: _setSupplier,
                    ),
                    TextInput(
                      t('Supplier\'s bill number'),
                      _theirNumber,
                      key: const Key('purchase-their-number'),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DateInput(
                            t('Bill date'),
                            _date,
                            onChanged: (d) => setState(() => _date = d),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DateInput(
                            t('Due date'),
                            _due,
                            allowEmpty: true,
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
                    if (_places.length > 1)
                      ChoiceInput<int>(
                        t('Stock goes to'),
                        _location,
                        _places,
                        onChanged: (v) => setState(() => _location = v),
                      ),
                    SwitchInput(
                      t('Reverse charge'),
                      _reverseCharge,
                      subtitle: t('You pay the GST instead of the supplier'),
                      onChanged: (v) => setState(() => _reverseCharge = v),
                    ),
                  ],
                ),
                LineItemsEditor(
                  items: _items,
                  buying: true,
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
