import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/catalogue_sync.dart';
import '../core/barcode.dart';
import '../core/cart.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'customer_picker.dart';
import 'pay_screen.dart';
import 'scan_screen.dart';
import '../core/strings.dart';

/// What the Pay screen needs to finish a sale.
class BillDraft {
  BillDraft({
    required this.cart,
    required this.client,
    required this.locationId,
  });

  final Cart cart;
  final Map<String, dynamic>? client;
  final int? locationId;

  String get customerName => '${client?['name'] ?? 'Walk-in customer'}';

  Map<String, dynamic> payload() => {
    'client_id': client?['id'],
    'location_id': locationId,
    'invoice_type': 'retail',
    'issue_date': today(),
    'due_date': today(),
    'notes': null,
    'discount_type': 'percent',
    'discount_value': 0,
    'items': cart.toItems(),
  };
}

class NewBillScreen extends StatefulWidget {
  const NewBillScreen({super.key});

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final _cart = Cart();
  final _search = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  Map<String, dynamic>? _client;
  int? _locationId;
  bool _loading = true;
  String? _error;
  String _category = 'All';

  /// Set when the items shown were saved earlier because there is no signal.
  DateTime? _offlineSince;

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

  /// Loads the items. Normally only what changed since the last visit comes
  /// from the server; [full] (pull to refresh, or a day since the last full
  /// load) fetches every item again.
  Future<void> _load({bool full = false}) async {
    final session = SessionScope.read(context);
    final api = session.api;
    final scope = scopeOf(api);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = full
          ? null
          : await session.cache.loadCatalogue(scope).catchError((_) => null);
      final recent =
          saved != null &&
          saved.cursor != null &&
          saved.fullAt != null &&
          DateTime.now().difference(saved.fullAt!) < const Duration(hours: 24);
      final results = await Future.wait<Object>([
        syncCatalogue(
          api,
          cached: recent ? saved.products : null,
          since: recent ? saved.cursor : null,
        ),
        api
            .task('Inventory', 'overview')
            .catchError((_) => <String, dynamic>{}),
      ]);
      final sync = results[0] as CatalogueSync;
      final products = sync.products;
      final overview = results[1] as Map<String, dynamic>;
      final locations = overview['locations'] is List
          ? overview['locations'] as List
          : const [];
      final locationId =
          int.tryParse('${overview['defaultId'] ?? ''}') ??
          (locations.isNotEmpty
              ? int.tryParse('${(locations.first as Map)['id']}')
              : null);
      // Keep a copy so the counter keeps working when the signal drops.
      session.cache
          .saveCatalogue(
            scope,
            products,
            locationId ?? _locationId,
            cursor: sync.cursor,
            fullAt: sync.full ? DateTime.now() : saved?.fullAt,
          )
          .catchError((_) {});
      if (!mounted) return;
      setState(() {
        _products = products;
        _locationId = locationId ?? _locationId;
        _offlineSince = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      final saved = e.isNetwork
          ? await session.cache.loadCatalogue(scope).catchError((_) => null)
          : null;
      if (!mounted) return;
      setState(() {
        if (saved != null && saved.products.isNotEmpty) {
          _products = saved.products;
          _locationId = saved.locationId;
          _offlineSince = saved.savedAt;
        } else {
          _error = e.message;
        }
        _loading = false;
      });
    }
  }

  List<String> get _categories {
    final set = <String>{};
    for (final p in _products) {
      set.add(
        '${p['pos_category'] ?? ''}'.trim().isEmpty
            ? 'Others'
            : '${p['pos_category']}',
      );
    }
    return ['All', ...set.toList()..sort()];
  }

  List<Map<String, dynamic>> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _products.where((p) {
      final cat = '${p['pos_category'] ?? ''}'.trim().isEmpty
          ? 'Others'
          : '${p['pos_category']}';
      if (_category != 'All' && cat != _category) return false;
      if (q.isEmpty) return true;
      return [
        p['name'],
        p['sku'],
        p['barcode'],
        p['pos_category'],
      ].any((v) => '${v ?? ''}'.toLowerCase().contains(q));
    }).toList();
  }

  /// Enter on the search box adds an exact barcode or SKU match, like the web counter.
  void _addExact(String value) {
    final q = value.trim();
    if (q.isEmpty) return;
    final hit =
        findProductByCode(_products, q) ??
        (_visible.length == 1 ? _visible.first : null);
    if (hit != null) {
      setState(() {
        _cart.add(hit);
        _search.clear();
      });
    }
  }

  /// One scanned code: add the item, or say plainly that it isn't known.
  ScanOutcome _onScanned(String code) {
    final hit = findProductByCode(_products, code);
    if (hit == null) {
      return ScanOutcome(
        t(
          'No item has barcode {code}. Add it to the item under More, Items and prices.',
          {'code': code},
        ),
      );
    }
    setState(() => _cart.add(hit));
    final id = int.tryParse('${hit['id']}') ?? 0;
    final qty = _cart.qtyOf(id);
    return ScanOutcome(
      qty > 1
          ? t('{item} added ({n} in bill)', {
              'item': hit['name'],
              'n': qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2),
            })
          : t('{item} added', {'item': hit['name']}),
      added: true,
    );
  }

  Future<void> _scan() async {
    final scanner = SessionScope.read(context).scanner ?? const CameraScanner();
    await scanner.scan(context, _onScanned);
    if (mounted) setState(() {});
  }

  Future<void> _pickCustomer() async {
    final picked = await Navigator.of(context).push<CustomerPick>(
      MaterialPageRoute(builder: (_) => const CustomerPicker()),
    );
    if (picked != null) setState(() => _client = picked.client);
  }

  Future<void> _charge() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PayScreen(
          draft: BillDraft(
            cart: _cart,
            client: _client,
            locationId: _locationId,
          ),
        ),
      ),
    );
    if (done == null || !mounted) return;
    setState(() {
      _cart.clear();
      _client = null;
    });
    // false means the shop owner tapped Done rather than Next bill.
    if (!done) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('New bill')),
        leading: IconButton(
          tooltip: t('Close'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: _pickCustomer,
                leading: _client == null
                    ? const CircleAvatar(
                        backgroundColor: AppColors.primarySoft,
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: AppColors.primary,
                        ),
                      )
                    : Avatar('${_client!['name']}'),
                title: Text(
                  _client == null
                      ? t('Walk-in customer')
                      : '${_client!['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _client == null
                      ? t('Tap to add a customer')
                      : '${_client!['mobile'] ?? _client!['company'] ?? ''}',
                ),
                trailing: _client == null
                    ? const Icon(Icons.chevron_right_rounded)
                    : IconButton(
                        tooltip: t('Remove customer'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _client = null),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              onSubmitted: _addExact,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: t('Search items or type a barcode'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? IconButton(
                        key: const Key('scan-barcode'),
                        tooltip: t('Scan barcode'),
                        color: AppColors.primary,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: _loading ? null : _scan,
                      )
                    : IconButton(
                        tooltip: t('Clear'),
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          if (_offlineSince != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OfflineNote(
                t(
                  'No internet. Showing items saved {when}. '
                  'Cash, UPI and card sales are kept on the phone and sent later.',
                  {'when': savedWhen(_offlineSince!)},
                ),
              ),
            ),
          if (!_loading && _categories.length > 2)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final c in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c == 'All' || c == 'Others' ? t(c) : c),
                        selected: _category == c,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(child: _productList()),
        ],
      ),
      bottomNavigationBar: _cart.isEmpty ? null : _chargeBar(),
    );
  }

  Widget _productList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetry(_error!, onRetry: _load);
    final items = _visible;
    if (items.isEmpty) {
      return EmptyNote(
        _products.isEmpty
            ? t('No items yet. Add products on the web app and pull to refresh.')
            : t('No item matches your search.'),
        icon: Icons.inventory_2_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(full: true),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final p = items[i];
          final id = int.tryParse('${p['id']}') ?? 0;
          final qty = _cart.qtyOf(id);
          final stock = toNum(p['available_stock']);
          final tracks = toNum(p['track_stock']) > 0;
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p['name']}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${inr(p['price'])} / ${p['unit'] ?? 'Nos'}'
                          '${tracks ? ' · ${t('{n} in stock', {'n': stock.toStringAsFixed(stock == stock.roundToDouble() ? 0 : 2)})}' : ''}',
                          style: TextStyle(
                            color: tracks && stock <= 0
                                ? AppColors.danger
                                : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _Stepper(
                    qty: qty,
                    onAdd: () => setState(() => _cart.add(p)),
                    onRemove: () => setState(() => _cart.remove(id)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chargeBar() {
    final count = _cart.itemCount;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plural(count, '{n} item', '{n} items'),

                    style: const TextStyle(color: AppColors.muted),
                  ),
                  Text(
                    inr(_cart.total),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 170,
              child: FilledButton(onPressed: _charge, child: Text(t('Charge'))),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.qty,
    required this.onAdd,
    required this.onRemove,
  });

  final double qty;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    if (qty <= 0) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(84, 44),
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
        ),
        onPressed: onAdd,
        child: Text(t('Add')),
      );
    }
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: t('One less'),
            onPressed: onRemove,
            icon: const Icon(Icons.remove_rounded, color: Colors.white),
          ),
          Text(
            qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          IconButton(
            tooltip: t('One more'),
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
