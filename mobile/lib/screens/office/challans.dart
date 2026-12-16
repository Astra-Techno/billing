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
import 'invoice_form_screen.dart';

/// Delivery challans: goods sent out without a bill, as on the web page.
class ChallansScreen extends StatelessWidget {
  const ChallansScreen({super.key});

  @override
  Widget build(BuildContext context) => DocListScreen(
    title: t('Delivery challans'),
    query: 'DeliveryChallan',
    sortBy: 'd.created_at',
    searchHint: t('Challan number, customer or vehicle'),
    filters: [(null, t('All'))],
    emptyText: t('No delivery challans yet.'),
    row: (r) => (
      title: '${r['number'] ?? ''}',
      subtitle: [
        '${r['client_name'] ?? ''}',
        shortDate(r['challan_date']),
        if ('${r['vehicle_no'] ?? ''}'.isNotEmpty) '${r['vehicle_no']}',
      ].join(' · '),
      amount: null,
      status: '${r['status'] ?? ''}',
    ),
    open: (context, r) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChallanDetailScreen(id: int.parse('${r['id']}')),
      ),
    ),
    addLabel: t('New challan'),
    add: (context) =>
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ChallanFormScreen())),
  );
}

/// One delivery challan, with ways to change it, delete it or make a bill
/// from its items.
class ChallanDetailScreen extends StatefulWidget {
  const ChallanDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<ChallanDetailScreen> createState() => _ChallanDetailState();
}

class _ChallanDetailState extends State<ChallanDetailScreen> {
  Map<String, dynamic>? _dc;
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
        api.item('DeliveryChallan', {'id': widget.id}),
        api
            .list('DeliveryChallan:items', {'dc_id': widget.id})
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _dc = results[0] as Map<String, dynamic>;
        _items = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ChallanFormScreen(id: widget.id)),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this challan?'),
      body: t('The challan is removed for good. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'DeliveryChallan', 'delete', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    showMessage(context, t('Challan deleted'));
    nav.pop(true);
  }

  /// Opens a new bill for the same customer and items. Items from the
  /// shop's list get today's price; typed items start at zero.
  Future<void> _makeBill() async {
    final dc = _dc!;
    final api = SessionScope.read(context).api;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final lines = <LineItem>[];
    for (final r in _items) {
      final pid = int.tryParse('${r['product_id'] ?? ''}');
      LineItem line;
      if (pid != null) {
        try {
          final p = await api.item('Product', {'id': pid});
          line = p.isEmpty ? LineItem.fromRow(r) : LineItem.fromProduct(p);
          line.description = '${r['description'] ?? line.description}';
        } on ApiException catch (_) {
          line = LineItem.fromRow(r);
        }
      } else {
        line = LineItem.fromRow(r);
      }
      line.quantity = toNum(r['quantity']);
      line.unit = '${r['unit'] ?? line.unit}';
      lines.add(line);
    }
    if (!mounted) return;
    setState(() => _acting = false);
    await nav.push(
      MaterialPageRoute(
        builder: (_) => InvoiceFormScreen(
          client: {
            'id': dc['client_id'],
            'name': dc['client_name'],
            'mobile': dc['client_mobile'],
          },
          prefill: (
            items: lines,
            notes: t('Against delivery challan {number}', {
              'number': dc['number'] ?? '',
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dc = _dc;
    String v(String k) => '${dc?[k] ?? ''}';
    return Scaffold(
      appBar: AppBar(
        title: Text(dc == null ? t('Delivery challan') : v('number')),
        actions: [
          if (dc != null)
            PopupMenuButton<String>(
              key: const Key('challan-menu'),
              enabled: !_acting,
              onSelected: (x) => x == 'edit' ? _edit() : _delete(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(t('Edit challan'))),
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
      body: dc == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  DocHeader(
                    name: v('client_name'),
                    mobile: v('client_mobile'),
                    status: v('status'),
                    lines: [
                      t('Dated {date}', {
                        'date': shortDate(dc['challan_date']),
                      }),
                    ],
                  ),
                  if (v('vehicle_no').isNotEmpty ||
                      v('driver_name').isNotEmpty ||
                      v('destination').isNotEmpty)
                    FormSection(
                      title: t('Transport'),
                      children: [
                        if (v('vehicle_no').isNotEmpty)
                          InfoRow(t('Vehicle number'), v('vehicle_no')),
                        if (v('driver_name').isNotEmpty)
                          InfoRow(t('Driver'), v('driver_name')),
                        if (v('destination').isNotEmpty)
                          InfoRow(t('Deliver to'), v('destination')),
                      ],
                    ),
                  ItemsCard(_items, withPrices: false),
                  if (v('notes').isNotEmpty)
                    FormSection(
                      title: t('Notes'),
                      children: [Text(v('notes'))],
                    ),
                ],
              ),
            ),
      bottomNavigationBar: dc == null || v('status') == 'cancelled'
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  key: const Key('challan-bill'),
                  onPressed: _acting ? null : _makeBill,
                  icon: const Icon(Icons.receipt_long_rounded),
                  label: Text(t('Make bill from these items')),
                ),
              ),
            ),
    );
  }
}

/// Makes or changes a delivery challan. A challan lists what goes out and
/// how much, without prices.
class ChallanFormScreen extends StatefulWidget {
  const ChallanFormScreen({super.key, this.id});

  final int? id;

  @override
  State<ChallanFormScreen> createState() => _ChallanFormState();
}

class _ChallanFormState extends State<ChallanFormScreen> {
  Map<String, dynamic>? _client;
  String _date = today();
  final _vehicle = TextEditingController();
  final _driver = TextEditingController();
  final _destination = TextEditingController();
  final _notes = TextEditingController();
  final _items = <LineItem>[];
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
    for (final c in [_vehicle, _driver, _destination, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _loading = true);
    try {
      final results = await Future.wait<Object>([
        api.item('DeliveryChallan', {'id': widget.id}),
        api
            .list('DeliveryChallan:items', {'dc_id': widget.id})
            .then((r) => r.rows),
      ]);
      final dc = results[0] as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _client = {
          'id': dc['client_id'],
          'name': dc['client_name'],
          'mobile': dc['client_mobile'],
        };
        _date = '${dc['challan_date'] ?? _date}';
        _vehicle.text = '${dc['vehicle_no'] ?? ''}';
        _driver.text = '${dc['driver_name'] ?? ''}';
        _destination.text = '${dc['destination'] ?? ''}';
        _notes.text = '${dc['notes'] ?? ''}';
        _number = dc['number']?.toString();
        _items
          ..clear()
          ..addAll(
            (results[1] as List<Map<String, dynamic>>).map(LineItem.fromRow),
          );
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_client == null) {
      setState(() => _error = t('Pick a customer for the challan.'));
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
      final data = await SessionScope.read(context).api
          .task('DeliveryChallan', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.id,
            'client_id': _client!['id'],
            'challan_date': _date,
            'vehicle_no': _vehicle.text.trim(),
            'driver_name': _driver.text.trim(),
            'destination': _destination.text.trim(),
            'notes': _notes.text.trim(),
            'items': [
              for (final l in _items)
                {
                  'product_id': ?l.productId,
                  'description': l.description.trim(),
                  'hsn_sac': l.hsnSac.trim(),
                  'unit': l.unit,
                  'quantity': l.quantity,
                },
            ],
          });
      if (!mounted) return;
      final id = int.tryParse('${data['id'] ?? ''}');
      if (_editing || id == null) {
        nav.pop(true);
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => ChallanDetailScreen(id: id)),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        _editing
            ? t('Change challan {number}', {'number': _number ?? ''})
            : t('New challan'),
      ),
    ),
    bottomNavigationBar: _loading
        ? null
        : SaveBar(label: t('Save challan'), busy: _saving, onPressed: _save),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              FormError(_error),
              FormSection(
                children: [
                  CustomerField(
                    client: _client,
                    onPicked: (c) => setState(() => _client = c),
                  ),
                  DateInput(
                    t('Challan date'),
                    _date,
                    onChanged: (d) => setState(() => _date = d),
                  ),
                ],
              ),
              LineItemsEditor(
                items: _items,
                withPrices: false,
                withDiscount: false,
                onChanged: () => setState(() {}),
              ),
              FormSection(
                title: t('Transport'),
                children: [
                  TextInput(
                    t('Vehicle number'),
                    _vehicle,
                    key: const Key('challan-vehicle'),
                    capitalization: TextCapitalization.characters,
                  ),
                  TextInput(t('Driver'), _driver),
                  TextInput(t('Deliver to'), _destination, maxLines: 2),
                  TextInput(t('Notes'), _notes, maxLines: 3),
                ],
              ),
            ],
          ),
  );
}
