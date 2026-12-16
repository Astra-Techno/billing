import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cart.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'customer_picker.dart';
import 'pay_screen.dart';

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        api.all('Product'),
        api
            .task('Inventory', 'overview')
            .catchError((_) => <String, dynamic>{}),
      ]);
      final products = (results[0] as List<Map<String, dynamic>>)
          .where((p) => '${p['active'] ?? 1}' != '0')
          .toList();
      final overview = results[1] as Map<String, dynamic>;
      final locations = overview['locations'] is List
          ? overview['locations'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        _products = products;
        _locationId =
            int.tryParse('${overview['defaultId'] ?? ''}') ??
            (locations.isNotEmpty
                ? int.tryParse('${(locations.first as Map)['id']}')
                : null);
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
    final q = value.trim().toLowerCase();
    if (q.isEmpty) return;
    Map<String, dynamic>? hit;
    for (final p in _products) {
      if ('${p['barcode'] ?? ''}'.toLowerCase() == q ||
          '${p['sku'] ?? ''}'.toLowerCase() == q) {
        hit = p;
        break;
      }
    }
    hit ??= _visible.length == 1 ? _visible.first : null;
    if (hit != null) {
      setState(() {
        _cart.add(hit!);
        _search.clear();
      });
    }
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
        title: const Text('New bill'),
        leading: IconButton(
          tooltip: 'Close',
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
                  _client == null ? 'Walk-in customer' : '${_client!['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _client == null
                      ? 'Tap to add a customer'
                      : '${_client!['mobile'] ?? _client!['company'] ?? ''}',
                ),
                trailing: _client == null
                    ? const Icon(Icons.chevron_right_rounded)
                    : IconButton(
                        tooltip: 'Remove customer',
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
                hintText: 'Search items or type a barcode',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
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
                        label: Text(c),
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
            ? 'No items yet. Add products on the web app and pull to refresh.'
            : 'No item matches your search.',
        icon: Icons.inventory_2_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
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
                          '${tracks ? ' · ${stock.toStringAsFixed(stock == stock.roundToDouble() ? 0 : 2)} in stock' : ''}',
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
                    '${count.toStringAsFixed(count == count.roundToDouble() ? 0 : 2)} '
                    '${count == 1 ? 'item' : 'items'}',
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
              child: FilledButton(
                onPressed: _charge,
                child: const Text('Charge'),
              ),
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
        child: const Text('Add'),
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
            tooltip: 'One less',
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
            tooltip: 'One more',
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
