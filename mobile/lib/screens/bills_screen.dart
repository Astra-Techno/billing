import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../main.dart';
import '../theme.dart';
import 'office/invoice_form_screen.dart';
import '../widgets/common.dart';
import 'bill_detail_screen.dart';
import '../core/strings.dart';

/// Status values the server stores, with the words the shop owner sees.
/// 'unpaid' (sent, part paid and overdue together) needs a server with
/// `filter.unpaid`; an older one gets 'sent' in its place.
List<(String, String)> billFilters({required bool allUnpaid}) => [
  ('all', t('All')),
  allUnpaid ? ('unpaid', t('Unpaid')) : ('sent', t('Unpaid')),
  ('partial', t('Part paid')),
  ('overdue', t('Overdue')),
  ('paid', t('Paid')),
  ('draft', t('Draft')),
];

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key});

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  static const _pageSize = 30;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  String _filter = 'all';
  final List<Map<String, dynamic>> _rows = [];
  int _page = 1;
  int _total = 0;
  bool _loading = false;
  String? _error;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    billsChanged.addListener(_reload);
    billsFilterRequest.addListener(_applyRequestedFilter);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
        _more();
      }
    });
    _applyRequestedFilter();
    _reload();
  }

  @override
  void dispose() {
    billsChanged.removeListener(_reload);
    billsFilterRequest.removeListener(_applyRequestedFilter);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _applyRequestedFilter() {
    final f = billsFilterRequest.value;
    if (f == null) return;
    billsFilterRequest.value = null;
    final allUnpaid = SessionScope.read(context).dayTotals.value;
    final next = f == 'unpaid' && !allUnpaid ? 'sent' : f;
    if (next != _filter) {
      setState(() => _filter = next);
      _reload();
    }
  }

  Map<String, dynamic> get _params => {
    'sort_by': 'i.created_at',
    'sort_order': 'desc',
    'limit': _pageSize,
    'page': _page,
    if (_filter == 'unpaid')
      'filter.unpaid': 1
    else if (_filter != 'all')
      'filter.status': _filter,
    if (_search.text.trim().isNotEmpty)
      'filter.search': '%${_search.text.trim()}%',
  };

  Future<void> _reload() async {
    _page = 1;
    await _fetch(replace: true);
  }

  Future<void> _more() async {
    if (_loading || _rows.length >= _total) return;
    _page++;
    await _fetch(replace: false);
  }

  Future<void> _fetch({required bool replace}) async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await SessionScope.read(context).api.list('Invoice', _params);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        if (replace) _rows.clear();
        _rows.addAll(res.rows);
        _total = res.total;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _requestSeq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _requestSeq) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Bills')),
        actions: [
          TextButton.icon(
            key: const Key('new-invoice'),
            onPressed: () => openInvoiceForm(context),
            icon: const Icon(Icons.post_add_rounded),
            label: Text(t('New invoice')),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: t('Search bill number, customer or phone'),
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: SessionScope.read(context).dayTotals,
            builder: (context, allUnpaid, _) => SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final (key, label) in billFilters(allUnpaid: allUnpaid))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: _filter == key,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: _filter == key
                              ? AppColors.primary
                              : AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          setState(() => _filter = key);
                          _reload();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: _error != null && _rows.isEmpty
                  ? ListView(children: [ErrorRetry(_error!, onRetry: _reload)])
                  : _rows.isEmpty && !_loading
                  ? ListView(children: [EmptyNote(t('No bills here.'))])
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: _rows.length + (_loading ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i >= _rows.length) {
                          return const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final b = _rows[i];
                        return BillTile(
                          b,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  BillDetailScreen(id: int.parse('${b['id']}')),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
