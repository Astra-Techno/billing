import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import 'locations_screen.dart';

/// Words for a stock movement's kind.
String moveKind(String kind) => switch (kind) {
  'opening' => t('Opening stock'),
  'purchase' => t('Received'),
  'purchase_return' => t('Returned to supplier'),
  'sale' => t('Sold'),
  'sale_return' => t('Returned by customer'),
  'adjustment' => t('Correction'),
  'damage' => t('Damaged or lost'),
  'count' => t('Counted'),
  'transfer_out' => t('Sent to another place'),
  'transfer_in' => t('Received from another place'),
  _ => kind,
};

String _qty(dynamic v) => plainNumber(toNum(v));

/// Stock in each shop and godown, recent movements and transfers, as on the
/// web Inventory page. Counts and corrections are made from here.
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  int? _location;
  String _view = 'stock';
  String _show = 'all';
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _error = null);
    try {
      final data = await api.task('Inventory', 'overview', {
        'location_id': ?_location,
      });
      if (mounted) setState(() => _data = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      // Anything else (an answer the app can't read) used to leave the
      // spinner turning for ever. Show it with a way to try again instead.
      if (mounted) {
        setState(() => _error = t('Could not load the stock. Try again.'));
      }
    }
  }

  List<Map<String, dynamic>> _list(String key) => [
    for (final r in (_data?[key] as List? ?? const []))
      if (r is Map<String, dynamic>) r,
  ];

  Future<void> _adjust(Map<String, dynamic> row) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AdjustSheet(
        row: row,
        locations: _list('locations')
            .where((l) => toNum(l['active']) > 0)
            .toList(),
      ),
    );
    if (saved == true) {
      await _load();
      if (mounted) showMessage(context, t('Stock updated'));
    }
  }

  Future<void> _settings() async {
    final s = (_data?['settings'] as Map?) ?? const {};
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _StockRulesDialog(
        mode: '${s['inventory_mode'] ?? 'none'}',
        advanced: toNum(s['inventory_advanced']) > 0,
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _transfer() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TransferFormScreen(
          locations: _list('locations')
              .where((l) => toNum(l['active']) > 0)
              .toList(),
        ),
      ),
    );
    if (saved == true) {
      setState(() => _view = 'transfers');
      await _load();
    }
  }

  Future<void> _transferStep(Map<String, dynamic> tr, String method) async {
    final send = method == 'dispatchTransfer';
    final ok = await confirm(
      context,
      title: send ? t('Send this stock now?') : t('Mark this stock received?'),
      body: send
          ? t('The items leave {from} now and show as on the way.', {
              'from': tr['from_name'],
            })
          : t('The items are added to {to}.', {'to': tr['to_name']}),
      action: send ? t('Send') : t('Received'),
    );
    if (!ok || !mounted) return;
    final done = await runTask(context, 'Inventory', method, {'id': tr['id']});
    if (done != null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Stock')),
        actions: [
          PopupMenuButton<String>(
            key: const Key('stock-menu'),
            onSelected: (v) async {
              if (v == 'places') {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LocationsScreen()),
                );
                await _load();
              } else if (v == 'rules') {
                await _settings();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'places',
                child: Text(t('Shops and godowns')),
              ),
              PopupMenuItem(value: 'rules', child: Text(t('Stock rules'))),
            ],
          ),
        ],
      ),
      floatingActionButton: data == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('new-transfer'),
              onPressed: _transfer,
              icon: const Icon(Icons.swap_horiz_rounded),
              label: Text(t('Move stock')),
            ),
      body: data == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  /// The page scrolls as one list, but only the rows on screen are built.
  /// A shop with thousands of items used to build every row at once (and
  /// again on every tap), which froze the phone for seconds.
  Widget _body() {
    final summary = (_data?['summary'] as Map?) ?? const {};
    final locations = _list('locations')
        .where((l) => toNum(l['active']) > 0)
        .toList();
    return CustomScrollView(
      key: const Key('stock-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverList.list(
            children: [
              Row(
                children: [
                  _stat(
                    t('Items'),
                    '${summary['products'] ?? 0}',
                    AppColors.ink,
                  ),
                  _stat(
                    t('Running low'),
                    '${summary['low'] ?? 0}',
                    AppColors.warn,
                  ),
                  _stat(
                    t('Out of stock'),
                    '${summary['out'] ?? 0}',
                    AppColors.danger,
                  ),
                ],
              ),
              if (summary['value'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    t('Stock worth {amount} at cost', {
                      'amount': inr(summary['value']),
                    }),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
              if (locations.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(t('All places')),
                      selected: _location == null,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _location = null);
                        _load();
                      },
                    ),
                    for (final l in locations)
                      ChoiceChip(
                        label: Text('${l['name']}'),
                        selected: _location == int.tryParse('${l['id']}'),
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(
                            () => _location = int.tryParse('${l['id']}'),
                          );
                          _load();
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'stock', label: Text(t('Stock'))),
                  ButtonSegment(value: 'moves', label: Text(t('Moves'))),
                  ButtonSegment(
                    value: 'transfers',
                    label: Text(t('Transfers')),
                  ),
                ],
                selected: {_view},
                onSelectionChanged: (s) => setState(() => _view = s.first),
              ),
              const SizedBox(height: 10),
              if (_view == 'stock') ..._stockFilters(),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: switch (_view) {
            'moves' => _moves(),
            'transfers' => _transfers(),
            _ => _stock(locations.length > 1 && _location == null),
          },
        ),
      ],
    );
  }

  Widget _stat(String label, String value, Color color) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );

  /// Rows in a white card, built only as they scroll into view.
  Widget _rows(int count, Widget Function(int i) row) => DecoratedSliver(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.line),
    ),
    sliver: SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      sliver: SliverList.builder(
        itemCount: count,
        itemBuilder: (_, i) => row(i),
      ),
    ),
  );

  Widget _empty(String text, {IconData icon = Icons.receipt_long_outlined}) =>
      SliverToBoxAdapter(child: EmptyNote(text, icon: icon));

  /// Everything / Low or out, and a box to find an item by name or code.
  List<Widget> _stockFilters() => [
    Row(
      children: [
        ChoiceChip(
          label: Text(t('Everything')),
          selected: _show == 'all',
          showCheckmark: false,
          onSelected: (_) => setState(() => _show = 'all'),
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          key: const Key('stock-low'),
          label: Text(t('Low or out')),
          selected: _show == 'low',
          showCheckmark: false,
          onSelected: (_) => setState(() => _show = 'low'),
        ),
      ],
    ),
    const SizedBox(height: 8),
    TextField(
      key: const Key('stock-search'),
      controller: _search,
      onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
      decoration: InputDecoration(
        hintText: t('Find an item by name or code'),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: t('Clear'),
                onPressed: () => setState(() {
                  _search.clear();
                  _query = '';
                }),
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    ),
    const SizedBox(height: 8),
  ];

  /// The stock rows that match the chips and the search box.
  List<Map<String, dynamic>> stockRows() {
    final q = _query;
    return [
      for (final r in _list('stock'))
        if ((_show != 'low' ||
                toNum(r['quantity']) <= toNum(r['reorder_level'])) &&
            (q.isEmpty ||
                '${r['name'] ?? ''}'.toLowerCase().contains(q) ||
                '${r['sku'] ?? ''}'.toLowerCase().contains(q) ||
                '${r['barcode'] ?? ''}'.toLowerCase().contains(q)))
          r,
    ];
  }

  Widget _stock(bool showPlace) {
    final rows = stockRows();
    if (rows.isEmpty) {
      return _empty(
        _list('stock').isEmpty
            ? t(
                'No item keeps a stock count yet. Turn on Keep count of '
                'stock in an item.',
              )
            : _query.isNotEmpty
            ? t('No item matches that.')
            : t('Nothing is running low.'),
        icon: Icons.inventory_2_outlined,
      );
    }
    return _rows(rows.length, (i) {
      final r = rows[i];
      return ListTile(
        key: Key('stock-${r['product_id']}-${r['location_id']}'),
        onTap: () => _adjust(r),
        title: Text(
          '${r['name']}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            if (showPlace) '${r['location_name']}',
            if ('${r['sku'] ?? ''}'.isNotEmpty) '${r['sku']}',
          ].join(' · '),
          style: const TextStyle(color: AppColors.muted),
        ),
        trailing: _qtyBadge(r),
      );
    });
  }

  Widget _qtyBadge(Map<String, dynamic> r) {
    final q = toNum(r['quantity']);
    final low = q <= toNum(r['reorder_level']);
    final color = q <= 0
        ? AppColors.danger
        : low
        ? AppColors.warn
        : AppColors.ink;
    return Text(
      '${_qty(q)} ${r['unit'] ?? ''}',
      style: TextStyle(fontWeight: FontWeight.w800, color: color),
    );
  }

  Widget _moves() {
    final rows = _list('movements');
    if (rows.isEmpty) return _empty(t('No stock has moved yet.'));
    return _rows(rows.length, (i) {
      final m = rows[i];
      return ListTile(
        title: Text(
          '${m['product_name']}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            moveKind('${m['movement_type']}'),
            '${m['location_name']}',
            shortDate('${m['occurred_at'] ?? ''}'.split(' ').first),
            if ('${m['note'] ?? ''}'.isNotEmpty) '${m['note']}',
          ].join(' · '),
          style: const TextStyle(color: AppColors.muted),
        ),
        trailing: Text(
          '${toNum(m['quantity']) > 0 ? '+' : ''}${_qty(m['quantity'])}',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: toNum(m['quantity']) > 0
                ? AppColors.success
                : AppColors.danger,
          ),
        ),
      );
    });
  }

  Widget _transfers() {
    final rows = _list('transfers');
    if (rows.isEmpty) {
      return _empty(
        t('No stock moved between places yet.'),
        icon: Icons.swap_horiz_rounded,
      );
    }
    return _rows(rows.length, (i) {
      final tr = rows[i];
      return ListTile(
        title: Text(
          '${tr['from_name']} → ${tr['to_name']}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            '${tr['transfer_no']}',
            shortDate(tr['transfer_date']),
            switch ('${tr['status']}') {
              'draft' => t('Not sent yet'),
              'dispatched' => t('On the way'),
              'received' => t('Received'),
              final s => s,
            },
          ].join(' · '),
          style: const TextStyle(color: AppColors.muted),
        ),
        trailing: switch ('${tr['status']}') {
          'draft' => TextButton(
            key: Key('transfer-send-${tr['id']}'),
            onPressed: () => _transferStep(tr, 'dispatchTransfer'),
            child: Text(t('Send')),
          ),
          'dispatched' => TextButton(
            key: Key('transfer-receive-${tr['id']}'),
            onPressed: () => _transferStep(tr, 'receiveTransfer'),
            child: Text(t('Receive')),
          ),
          _ => const Icon(Icons.check_circle_rounded, color: AppColors.success),
        },
      );
    });
  }
}

/// Counts, receives or corrects the stock of one item in one place.
class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({required this.row, required this.locations});

  final Map<String, dynamic> row;
  final List<Map<String, dynamic>> locations;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  String _kind = 'count';
  late int? _location = int.tryParse('${widget.row['location_id'] ?? ''}');
  final _qty = TextEditingController();
  final _note = TextEditingController();
  final _batch = TextEditingController();
  String _expiry = '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    _batch.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final q = double.tryParse(_qty.text.replaceAll(',', '').trim());
    if (q == null || (_kind != 'count' && _kind != 'adjustment' && q <= 0)) {
      setState(() => _error = t('Enter how many.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).api.task('Inventory', 'adjust', {
        'product_id': widget.row['product_id'],
        'location_id': _location,
        'kind': _kind,
        'quantity': q,
        'note': _note.text.trim(),
        if (_batch.text.trim().isNotEmpty) 'batch_no': _batch.text.trim(),
        if (_expiry.isNotEmpty) 'expiry_date': _expiry,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final batches = toNum(r['batch_tracking']) > 0;
    final expiry = toNum(r['expiry_tracking']) > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${r['name']}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              t('{qty} now in {place}', {
                'qty': '${_qty0(r['quantity'])} ${r['unit'] ?? ''}',
                'place': r['location_name'],
              }),
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            FormError(_error),
            ChoiceInput<String>(t('What happened'), _kind, [
              ('count', t('I counted it')),
              ('purchase', t('New stock came in')),
              ('damage', t('Damaged or lost')),
              ('opening', t('Opening stock')),
              ('adjustment', t('Correction (+ or −)')),
            ], onChanged: (v) => setState(() => _kind = v ?? _kind)),
            const SizedBox(height: 12),
            if (widget.locations.length > 1) ...[
              ChoiceInput<int?>(t('Shop or godown'), _location, [
                for (final l in widget.locations)
                  (int.tryParse('${l['id']}'), '${l['name']}'),
              ], onChanged: (v) => setState(() => _location = v)),
              const SizedBox(height: 12),
            ],
            TextInput(
              _kind == 'count'
                  ? t('How many are there now')
                  : _kind == 'adjustment'
                  ? t('Change by (use − to take away)')
                  : t('How many'),
              _qty,
              key: const Key('adjust-qty'),
              keyboard: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            if (batches || expiry) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (batches) Expanded(child: TextInput(t('Batch'), _batch)),
                  if (batches && expiry) const SizedBox(width: 10),
                  if (expiry)
                    Expanded(
                      child: DateInput(
                        t('Expiry'),
                        _expiry,
                        allowEmpty: true,
                        onChanged: (d) => setState(() => _expiry = d),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextInput(t('Note (optional)'), _note),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('adjust-save'),
              onPressed: _busy ? null : _save,
              child: Text(t('Save')),
            ),
          ],
        ),
      ),
    );
  }

  static String _qty0(dynamic v) => plainNumber(toNum(v));
}

/// Whether a sale can take stock below zero, and the advanced stock tools.
class _StockRulesDialog extends StatefulWidget {
  const _StockRulesDialog({required this.mode, required this.advanced});

  final String mode;
  final bool advanced;

  @override
  State<_StockRulesDialog> createState() => _StockRulesDialogState();
}

class _StockRulesDialogState extends State<_StockRulesDialog> {
  late String _mode = widget.mode;
  late bool _advanced = widget.advanced;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Stock rules')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<String>(
            groupValue: _mode,
            onChanged: (v) => setState(() => _mode = v ?? _mode),
            child: Column(
              children: [
                for (final (v, title, sub) in [
                  (
                    'none',
                    t('Just keep count'),
                    t('Sales go through even with no stock.'),
                  ),
                  (
                    'warn',
                    t('Warn me'),
                    t('The counter warns when stock is short.'),
                  ),
                  (
                    'strict',
                    t('Stop the sale'),
                    t('A sale cannot take stock below zero.'),
                  ),
                ])
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: v,
                    title: Text(title),
                    subtitle: Text(sub),
                  ),
              ],
            ),
          ),
          SwitchInput(
            t('Batches, expiry and serial numbers'),
            _advanced,
            onChanged: (v) => setState(() => _advanced = v),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(t('Cancel')),
      ),
      FilledButton(
        onPressed: () async {
          final nav = Navigator.of(context);
          final done = await runTask(context, 'Inventory', 'saveSettings', {
            'mode': _mode,
            'advanced': _advanced,
          }, done: t('Stock rules saved'));
          if (done != null) nav.pop(true);
        },
        child: Text(t('Save')),
      ),
    ],
  );
}

/// Moves stock from one shop or godown to another.
class TransferFormScreen extends StatefulWidget {
  const TransferFormScreen({super.key, required this.locations});

  final List<Map<String, dynamic>> locations;

  @override
  State<TransferFormScreen> createState() => _TransferFormScreenState();
}

class _TransferFormScreenState extends State<TransferFormScreen> {
  int? _from;
  int? _to;
  String _date = today();
  final _notes = TextEditingController();
  final _lines = <(Map<String, dynamic>, TextEditingController)>[];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ids = [for (final l in widget.locations) int.tryParse('${l['id']}')];
    final def = widget.locations.where((l) => toNum(l['is_default']) > 0);
    _from = def.isNotEmpty
        ? int.tryParse('${def.first['id']}')
        : (ids.isEmpty ? null : ids.first);
    _to = ids.firstWhere((i) => i != _from, orElse: () => null);
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final (_, c) in _lines) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final p = await pickProduct(context);
    if (p == null || !mounted) return;
    setState(() => _lines.add((p, TextEditingController(text: '1'))));
  }

  Future<void> _save() async {
    if (_from == null || _to == null || _from == _to) {
      setState(() => _error = t('Choose two different places.'));
      return;
    }
    final items = [
      for (final (p, c) in _lines)
        if (parseAmount(c.text) > 0)
          {
            'product_id': p['id'],
            'quantity': parseAmount(c.text),
            'batch_no': null,
            'expiry_date': null,
          },
    ];
    if (items.isEmpty) {
      setState(() => _error = t('Add at least one item.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).api.task('Inventory', 'createTransfer', {
        'from_location_id': _from,
        'to_location_id': _to,
        'transfer_date': _date,
        'notes': _notes.text.trim(),
        'items': items,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = [
      for (final l in widget.locations)
        (int.tryParse('${l['id']}'), '${l['name']}'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('Move stock'))),
      bottomNavigationBar: SaveBar(
        label: t('Save transfer'),
        busy: _saving,
        onPressed: _save,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          FormError(_error),
          if (widget.locations.length < 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                t(
                  'Add a second shop or godown first, under Shops and godowns.',
                ),
                style: const TextStyle(color: AppColors.warn),
              ),
            ),
          FormSection(
            children: [
              ChoiceInput<int?>(
                t('From'),
                _from,
                places,
                onChanged: (v) => setState(() => _from = v),
              ),
              ChoiceInput<int?>(
                t('To'),
                _to,
                places,
                onChanged: (v) => setState(() => _to = v),
              ),
              DateInput(
                t('Date'),
                _date,
                onChanged: (d) => setState(() => _date = d),
              ),
            ],
          ),
          FormSection(
            title: t('Items'),
            children: [
              for (var i = 0; i < _lines.length; i++)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_lines[i].$1['name']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    SizedBox(
                      width: 90,
                      child: TextInput(
                        t('Quantity'),
                        _lines[i].$2,
                        keyboard: moneyKeyboard,
                      ),
                    ),
                    IconButton(
                      tooltip: t('Remove this item'),
                      onPressed: () => setState(() {
                        _lines.removeAt(i).$2.dispose();
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              OutlinedButton.icon(
                key: const Key('transfer-add'),
                onPressed: _add,
                icon: const Icon(Icons.add_rounded),
                label: Text(t('Add item')),
              ),
            ],
          ),
          FormSection(children: [TextInput(t('Notes'), _notes, maxLines: 2)]),
        ],
      ),
    );
  }
}
