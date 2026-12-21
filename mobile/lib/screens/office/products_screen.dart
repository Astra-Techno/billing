import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/barcode.dart';
import '../../core/format.dart';
import '../../core/line_item.dart';
import '../../core/paged_list.dart';
import '../../core/reference.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../scan_screen.dart';

/// The shop's items and services, with search and a filter, as on the web
/// Products page. Tapping one opens its form.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'active';
  late final _list = PagedRows(_fetch);
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> get _rows => _list.rows;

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

  Future<ListPage> _fetch(int page, int limit) {
    final q = _search.text.trim();
    return SessionScope.read(context).api.list('Product', {
      'limit': limit,
      'page': page,
      'sort_by': 'p.name',
      'sort_order': 'asc',
      if (q.isNotEmpty) 'filter.search': '%$q%',
      'filter.active': _filter == 'off' ? 0 : 1,
      if (_filter == 'product' || _filter == 'service') 'filter.type': _filter,
    });
  }

  /// Reads the first page again: on open, a new search or filter, a pull
  /// and after a save.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await _list.reset() || !mounted) return;
      setState(() => _loading = false);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  /// Near the end of a scroll; after a failed page, waits for Show more.
  void _autoMore() {
    if (!_list.failed) _more();
  }

  /// Adds the next page, near the end of the list or on Show more.
  Future<void> _more() async {
    if (!mounted || !_list.hasMore || _list.loadingMore) return;
    final fetching = _list.more();
    setState(() {}); // shows the spinner
    try {
      await fetching;
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _open([int? id]) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => ProductFormScreen(id: id)));
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final filters = [
      ('active', t('In use')),
      ('product', t('Goods')),
      ('service', t('Services')),
      ('off', t('Switched off')),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('Items and prices'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-product'),
        onPressed: () => _open(),
        icon: const Icon(Icons.add_rounded),
        label: Text(t('Add item')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), _load);
              },
              decoration: InputDecoration(
                hintText: t('Item name, HSN or SKU'),
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final (key, label) in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _filter == key,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _filter = key);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _error != null
                  ? ListView(children: [ErrorRetry(_error!, onRetry: _load)])
                  : _loading && _rows.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                  ? ListView(
                      children: [
                        EmptyNote(
                          t('No item found.'),
                          icon: Icons.inventory_2_outlined,
                        ),
                      ],
                    )
                  : NotificationListener<ScrollNotification>(
                      onNotification: (n) => nearListEnd(n, _autoMore),
                      // Built row by row as they scroll into view, so a
                      // shop with thousands of items stays quick.
                      child: ListView.separated(
                        key: const Key('product-list'),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        itemCount: _rows.length + (_list.hasMore ? 1 : 0),
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) => i == _rows.length
                            ? LoadMoreRow(
                                loading: _list.loadingMore,
                                shown: _rows.length,
                                total: _list.total,
                                onMore: _more,
                              )
                            : _tile(_rows[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> p) {
    final gst = toNum(p['gst_rate']);
    final details = [
      if (p['type'] == 'service') t('Service'),
      if (gst > 0) t('GST {rate}%', {'rate': plainNumber(gst)}),
      if ('${p['sku'] ?? ''}'.isNotEmpty) '${p['sku']}',
      if ('${p['hsn_sac'] ?? ''}'.isNotEmpty) 'HSN ${p['hsn_sac']}',
    ].join(' · ');
    return ListTile(
      key: Key('product-${p['id']}'),
      tileColor: Colors.white,
      onTap: () => _open(int.tryParse('${p['id']}')),
      title: Text(
        '${p['name']}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: details.isEmpty
          ? null
          : Text(details, style: const TextStyle(color: AppColors.muted)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            inr(p['price']),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            '/ ${p['unit'] ?? 'Nos'}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Adds or changes one item or service, with all the fields of the web
/// form: prices, GST, codes, stock tracking and batches.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.id});

  final int? id;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  String _type = 'product';
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _hsn = TextEditingController();
  String _unit = 'Nos';
  final _price = TextEditingController();
  bool _includesTax = true;
  int? _taxRateId;
  final _purchase = TextEditingController();
  final _mrp = TextEditingController();
  String _discountType = 'percent';
  final _discount = TextEditingController();
  final _sku = TextEditingController();
  final _barcode = TextEditingController();
  bool _trackStock = true;
  final _reorder = TextEditingController();
  bool _batches = false;
  bool _expiry = false;
  bool _serials = false;
  final _description = TextEditingController();
  bool _active = true;

  /// Per-shop prices set on the web. Sent back as they are, because the
  /// server replaces them on every save.
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _taxRates = [];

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
    for (final c in [
      _name,
      _category,
      _hsn,
      _price,
      _purchase,
      _mrp,
      _discount,
      _sku,
      _barcode,
      _reorder,
      _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    try {
      final rates = await Reference.taxRates(api);
      Map<String, dynamic>? p;
      if (_editing) {
        final results = await Future.wait([
          api.item('Product', {'id': widget.id}),
          api.task('Product', 'loadForm', {'id': widget.id}),
        ]);
        p = results[0];
        _locations = [
          for (final l in (results[1]['product_locations'] as List? ?? []))
            if (l is Map)
              {
                'location_id': l['location_id'],
                'price': l['price'],
                'tax_rate_id': l['tax_rate_id'],
              },
        ];
      }
      if (!mounted) return;
      setState(() {
        _taxRates = rates;
        if (p == null) {
          final def = rates.where((r) => toNum(r['is_default']) > 0);
          if (def.isNotEmpty) _taxRateId = int.tryParse('${def.first['id']}');
        } else {
          String s(String k) => '${p![k] ?? ''}';
          String n(String k) {
            final v = toNum(p![k]);
            return p[k] == null || (v == 0 && k != 'price')
                ? ''
                : plainNumber(v);
          }

          _type = s('type') == 'service' ? 'service' : 'product';
          _name.text = s('name');
          _category.text = s('pos_category');
          _hsn.text = s('hsn_sac');
          _unit = s('unit').isEmpty ? 'Nos' : s('unit');
          _price.text = plainNumber(toNum(p['price']));
          _includesTax = toNum(p['price_includes_tax']) > 0;
          _taxRateId = int.tryParse(s('tax_rate_id'));
          _purchase.text = n('purchase_price');
          _mrp.text = n('mrp');
          _discountType = s('discount_type') == 'amount' ? 'amount' : 'percent';
          _discount.text = n('discount_value');
          _sku.text = s('sku');
          _barcode.text = s('barcode');
          _trackStock = toNum(p['track_stock']) > 0;
          _reorder.text = n('reorder_level');
          _batches = toNum(p['batch_tracking']) > 0;
          _expiry = toNum(p['expiry_tracking']) > 0;
          _serials = toNum(p['serial_tracking']) > 0;
          _description.text = s('description');
          _active = p['active'] == null || toNum(p['active']) > 0;
        }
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

  Future<void> _newBarcode() async {
    final data = await runTask(context, 'Product', 'generateBarcode', {});
    final code = data?['barcode'];
    if (code != null && mounted) setState(() => _barcode.text = '$code');
  }

  Future<void> _scanBarcode() async {
    final scanner = SessionScope.read(context).scanner ?? const CameraScanner();
    await scanner.scan(context, (code) {
      _barcode.text = code;
      return ScanOutcome(
        t('Barcode {code} read. Tap Done to keep it.', {'code': code}),
        added: true,
      );
    });
    if (mounted) setState(() {});
  }

  Map<String, dynamic> payload() {
    String? v(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final goods = _type == 'product';
    return {
      if (_editing) 'id': widget.id,
      'type': _type,
      'name': _name.text.trim(),
      'pos_category': _category.text.trim(),
      'hsn_sac': v(_hsn),
      'unit': _unit,
      'price': parseAmount(_price.text),
      'price_includes_tax': _includesTax,
      'tax_rate_id': _taxRateId,
      'purchase_price': parseAmount(_purchase.text),
      'mrp': _mrp.text.trim().isEmpty ? '' : parseAmount(_mrp.text),
      'discount_type': _discountType,
      'discount_value': parseAmount(_discount.text),
      'sku': _sku.text.trim(),
      'barcode': _barcode.text.trim(),
      'track_stock': goods && _trackStock,
      'reorder_level': parseAmount(_reorder.text),
      'batch_tracking': goods && _trackStock && _batches,
      'expiry_tracking': goods && _trackStock && _expiry,
      'serial_tracking': goods && _trackStock && _serials,
      'description': _description.text.trim(),
      if (_editing) 'is_active': _active,
      'locations': _locations,
    };
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      setState(() => _error = t('Enter the name (at least 2 letters).'));
      return;
    }
    if (_price.text.trim().isEmpty ||
        double.tryParse(_price.text.replaceAll(',', '').trim()) == null) {
      setState(() => _error = t('Enter the selling price.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).api
          .task('Product', _editing ? 'update' : 'create', payload());
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _switchOff() async {
    final ok = await confirm(
      context,
      title: t('Switch off {item}?', {'item': _name.text.trim()}),
      body: t(
        'It leaves the counter and the item lists. Old bills keep it, and '
        'you can switch it on again from Switched off.',
      ),
      action: t('Switch off'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final done = await runTask(context, 'Product', 'delete', {'id': widget.id});
    if (done != null) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final goods = _type == 'product';
    final units = {...defaultUnits, _unit}.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? t('Change item') : t('Add item')),
        actions: [
          if (_editing && _active)
            IconButton(
              key: const Key('product-off'),
              tooltip: t('Switch off'),
              onPressed: _switchOff,
              icon: const Icon(Icons.block_rounded),
            ),
        ],
      ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(label: t('Save'), busy: _saving, onPressed: _save),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                FormError(_error),
                FormSection(
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'product',
                          label: Text(t('Goods')),
                        ),
                        ButtonSegment(
                          value: 'service',
                          label: Text(t('Service')),
                        ),
                      ],
                      selected: {_type},
                      onSelectionChanged: (s) =>
                          setState(() => _type = s.first),
                    ),
                    TextInput(t('Name'), _name, key: const Key('product-name')),
                    TextInput(
                      t('Counter group (optional)'),
                      _category,
                      hint: t('Like Rice, Oil or Snacks'),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextInput(
                            t('HSN or SAC code'),
                            _hsn,
                            keyboard: TextInputType.text,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceInput<String>(
                            t('Unit'),
                            _unit,
                            [for (final u in units) (u, u)],
                            onChanged: (v) =>
                                setState(() => _unit = v ?? _unit),
                          ),
                        ),
                      ],
                    ),
                    if (_editing)
                      SwitchInput(
                        t('In use'),
                        _active,
                        onChanged: (v) => setState(() => _active = v),
                      ),
                  ],
                ),
                FormSection(
                  title: t('Price and GST'),
                  children: [
                    TextInput(
                      t('Selling price'),
                      _price,
                      key: const Key('product-price'),
                      keyboard: moneyKeyboard,
                      prefix: '₹ ',
                    ),
                    SwitchInput(
                      t('Price includes GST'),
                      _includesTax,
                      onChanged: (v) => setState(() => _includesTax = v),
                    ),
                    ChoiceInput<int?>(t('GST rate'), _taxRateId, [
                      (null, t('No GST')),
                      for (final r in _taxRates)
                        (
                          int.tryParse('${r['id']}'),
                          '${r['name'] ?? '${plainNumber(toNum(r['rate']))}%'}',
                        ),
                    ], onChanged: (v) => setState(() => _taxRateId = v)),
                    Row(
                      children: [
                        Expanded(
                          child: TextInput(
                            t('Buying price'),
                            _purchase,
                            keyboard: moneyKeyboard,
                            prefix: '₹ ',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextInput(
                            t('MRP'),
                            _mrp,
                            keyboard: moneyKeyboard,
                            prefix: '₹ ',
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextInput(
                            t('Discount on this item'),
                            _discount,
                            keyboard: moneyKeyboard,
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
                FormSection(
                  title: t('Codes'),
                  children: [
                    TextInput(
                      t('SKU or item code'),
                      _sku,
                      keyboard: TextInputType.text,
                    ),
                    TextInput(
                      t('Barcode'),
                      _barcode,
                      key: const Key('product-barcode'),
                      keyboard: TextInputType.number,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _scanBarcode,
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          label: Text(t('Scan')),
                        ),
                        OutlinedButton.icon(
                          key: const Key('product-new-barcode'),
                          onPressed: _newBarcode,
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: Text(t('Make a new barcode')),
                        ),
                      ],
                    ),
                  ],
                ),
                if (goods)
                  FormSection(
                    title: t('Stock'),
                    children: [
                      SwitchInput(
                        t('Keep count of stock'),
                        _trackStock,
                        onChanged: (v) => setState(() => _trackStock = v),
                      ),
                      if (_trackStock) ...[
                        TextInput(
                          t('Warn me when stock falls to'),
                          _reorder,
                          keyboard: moneyKeyboard,
                        ),
                        SwitchInput(
                          t('Track batches'),
                          _batches,
                          onChanged: (v) => setState(() => _batches = v),
                        ),
                        SwitchInput(
                          t('Track expiry dates'),
                          _expiry,
                          onChanged: (v) => setState(() => _expiry = v),
                        ),
                        SwitchInput(
                          t('Track serial numbers'),
                          _serials,
                          onChanged: (v) => setState(() => _serials = v),
                        ),
                      ],
                    ],
                  ),
                FormSection(
                  children: [
                    TextInput(t('Description'), _description, maxLines: 3),
                  ],
                ),
                if (_locations.isNotEmpty)
                  Text(
                    t('Prices set for each shop on the web stay as they are.'),
                    style: const TextStyle(color: AppColors.muted),
                  ),
              ],
            ),
    );
  }
}
