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

/// Orders the shop sends to suppliers, as on the web Purchase orders page.
class PurchaseOrdersScreen extends StatelessWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Purchase orders'),
    query: 'PurchaseOrder',
    sortBy: 'po.created_at',
    searchHint: t('Order number, supplier or amount'),
    filters: [
      (null, t('All')),
      ('draft', t('Draft')),
      ('sent', t('Sent')),
      ('received', t('Received')),
      ('cancelled', t('Cancelled')),
    ],
    emptyText: t('No purchase orders yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['supplier_name'] ?? ''}',
        shortDate(r['order_date']),
      ].join(' · '),
      amount: toNum(r['total']),
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseOrderDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New order'),
    add: (context) => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const PurchaseOrderFormScreen())),
  );
}

/// One purchase order: send it, mark it received, or make the purchase
/// bill from it.
class PurchaseOrderDetailScreen extends StatefulWidget {
  const PurchaseOrderDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<PurchaseOrderDetailScreen> createState() => _OrderDetailState();
}

class _OrderDetailState extends State<PurchaseOrderDetailScreen> {
  Map<String, dynamic>? _po;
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
        api.item('PurchaseOrder', {'id': widget.id}),
        api
            .list('PurchaseOrder:items', {'po_id': widget.id})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _po = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(String method, String done) async {
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseOrder', method, {
      'id': widget.id,
    }, done: done);
    if (mounted) setState(() => _acting = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _receive() async {
    final ok = await confirm(
      context,
      title: t('Mark this order as received?'),
      body: t(
        'The ordered items are added to stock now. If you will also save '
        'the supplier\'s bill for this order, saving that bill adds the '
        'stock again, so check the counts after.',
      ),
      action: t('Mark received'),
    );
    if (ok && mounted) {
      await _run('receive', t('Order marked as received'));
    }
  }

  Future<void> _cancel() async {
    final ok = await confirm(
      context,
      title: t('Cancel this order?'),
      body: t('The order stays in your records as cancelled.'),
      action: t('Cancel order'),
      danger: true,
    );
    if (ok && mounted) await _run('cancel', t('Order cancelled'));
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PurchaseOrderFormScreen(id: widget.id)),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this order?'),
      body: t('The draft is removed for good. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'PurchaseOrder', 'delete', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(context, t('Order deleted'));
    nav.pop(true);
  }

  Future<void> _makeBill() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PurchaseFormScreen(orderId: widget.id)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final po = _po;
    final status = '${po?['status'] ?? ''}';
    return Scaffold(
      appBar: AppBar(
        title: Text(po == null ? t('Purchase order') : '${po['number'] ?? ''}'),
        actions: [
          if (po != null && status != 'received' && status != 'cancelled')
            PopupMenuButton<String>(
              key: const Key('order-menu'),
              enabled: !_acting,
              onSelected: (v) => switch (v) {
                'edit' => _edit(),
                'cancel' => _cancel(),
                'delete' => _delete(),
                _ => null,
              },
              itemBuilder: (_) => [
                if (status == 'draft')
                  PopupMenuItem(value: 'edit', child: Text(t('Edit order'))),
                PopupMenuItem(value: 'cancel', child: Text(t('Cancel order'))),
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
      body: po == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: '${po['supplier_name'] ?? ''}',
                    mobile: po['supplier_mobile']?.toString(),
                    amount: toNum(po['total']),
                    status: status,
                    lines: [
                      [
                        t('Dated {date}', {
                          'date': shortDate(po['order_date']),
                        }),
                        if ('${po['expected_date'] ?? ''}'.isNotEmpty)
                          t('expected {date}', {
                            'date': shortDate(po['expected_date']),
                          }),
                      ].join(' · '),
                    ],
                  ),
                  ItemsCard(_items),
                  FormSection(
                    children: [
                      InfoRow(t('Subtotal'), inr(po['subtotal'])),
                      InfoRow(t('GST'), inr(po['tax_total'])),
                      InfoRow(t('Total'), inr(po['total']), bold: true),
                    ],
                  ),
                  if ('${po['notes'] ?? ''}'.isNotEmpty)
                    FormSection(
                      title: t('Notes'),
                      children: [Text('${po['notes']}')],
                    ),
                ],
              ),
            ),
      bottomNavigationBar: po == null ? null : _actions(status),
    );
  }

  Widget? _actions(String status) {
    final buttons = <Widget>[
      if (status == 'draft')
        OutlinedButton(
          key: const Key('order-send'),
          onPressed: _acting
              ? null
              : () => _run('send', t('Order marked as sent')),
          child: Text(t('Mark sent')),
        ),
      if (status == 'draft' || status == 'sent')
        OutlinedButton(
          key: const Key('order-receive'),
          onPressed: _acting ? null : _receive,
          child: Text(t('Mark received')),
        ),
      if (status == 'sent' || status == 'received')
        FilledButton.icon(
          key: const Key('order-bill'),
          onPressed: _acting ? null : _makeBill,
          icon: const Icon(Icons.receipt_long_rounded),
          label: Text(t('Save supplier\'s bill')),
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

/// Makes or changes a draft purchase order.
class PurchaseOrderFormScreen extends StatefulWidget {
  const PurchaseOrderFormScreen({super.key, this.id});

  final int? id;

  @override
  State<PurchaseOrderFormScreen> createState() => _OrderFormState();
}

class _OrderFormState extends State<PurchaseOrderFormScreen> {
  Map<String, dynamic>? _supplier;
  String _date = today();
  String _expected = '';
  int? _location;
  List<(int, String)> _places = [];
  final _items = <LineItem>[];
  final _notes = TextEditingController();
  String? _number;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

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
      try {
        final p = await loadPlaces(api);
        _places = p.places;
        _location = p.defaultId;
      } on ApiException catch (_) {
        // Without places the server uses the main shop.
      }
      if (_editing) {
        final results = await Future.wait<Object>([
          api.item('PurchaseOrder', {'id': widget.id}),
          api
              .list('PurchaseOrder:items', {'po_id': widget.id})
              .then((r) => r.rows),
        ]);
        final po = results[0] as Map<String, dynamic>;
        _supplier = {'id': po['supplier_id'], 'name': po['supplier_name']};
        _date = '${po['order_date'] ?? _date}';
        _expected = '${po['expected_date'] ?? ''}';
        _location = int.tryParse('${po['location_id'] ?? ''}') ?? _location;
        _notes.text = '${po['notes'] ?? ''}';
        _number = po['number']?.toString();
        _items.addAll(
          (results[1] as List<Map<String, dynamic>>).map(LineItem.fromRow),
        );
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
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
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final data = await SessionScope.read(context).api.task(
        'PurchaseOrder',
        _editing ? 'update' : 'create',
        {
          if (_editing) 'id': widget.id,
          'supplier_id': _supplier!['id'],
          'order_date': _date,
          if (_expected.isNotEmpty) 'expected_date': _expected,
          'location_id': ?_location,
          'notes': _notes.text.trim(),
          'items': [for (final l in _items) l.toJson()..remove('discount_pct')],
        },
      );
      if (!mounted) return;
      final id = int.tryParse('${data['id'] ?? ''}');
      if (_editing || id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => PurchaseOrderDetailScreen(id: id)),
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
              ? t('Change order {number}', {'number': _number ?? ''})
              : t('New purchase order'),
        ),
      ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(
              label: t('Save order · {amount}', {'amount': inr(totals.total)}),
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
                      onPicked: (c) => setState(() => _supplier = c),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DateInput(
                            t('Order date'),
                            _date,
                            onChanged: (d) => setState(() => _date = d),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DateInput(
                            t('Expected by'),
                            _expected,
                            allowEmpty: true,
                            onChanged: (d) => setState(() => _expected = d),
                          ),
                        ),
                      ],
                    ),
                    if (_places.length > 1)
                      ChoiceInput<int>(
                        t('Deliver to'),
                        _location,
                        _places,
                        onChanged: (v) => setState(() => _location = v),
                      ),
                  ],
                ),
                LineItemsEditor(
                  items: _items,
                  buying: true,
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
