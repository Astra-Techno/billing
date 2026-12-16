import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/form_bits.dart';
import 'office/customer_form_screen.dart';
import 'office/invoice_form_screen.dart';
import 'office/statement_screen.dart';
import 'bill_detail_screen.dart';
import '../core/strings.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _rows = [];
  double _toCollect = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    billsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    billsChanged.removeListener(_load);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _error = null);
    try {
      final q = _search.text.trim();
      final results = await Future.wait([
        api.list('Client', {
          'limit': 100,
          'sort_by': 'outstanding_balance',
          'sort_order': 'desc',
          if (q.isNotEmpty) 'filter.search': '%$q%',
        }),
        api.list('Dashboard:stats'),
      ]);
      if (!mounted) return;
      setState(() {
        _rows = results[0].rows;
        final stats = results[1].rows.isNotEmpty
            ? results[1].rows.first
            : const <String, dynamic>{};
        _toCollect = toNum(stats['total_outstanding']);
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

  Future<void> _add() async {
    final id = await openCustomerForm(context);
    if (id != null) {
      await _load();
      if (mounted) showMessage(context, t('Customer saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('Customers'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(t('Add')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.warnSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    color: AppColors.warn,
                    size: 30,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('To collect from customers'),
                          style: TextStyle(color: AppColors.warn),
                        ),
                        Text(
                          _loading ? '…' : inr(_toCollect),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warn,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), _load);
              },
              decoration: InputDecoration(
                hintText: t('Search name or phone'),
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              ErrorRetry(_error!, onRetry: _load)
            else if (_rows.isEmpty)
              EmptyNote(t('No customers yet.'), icon: Icons.people_alt_outlined)
            else
              Card(
                child: Column(
                  children: [
                    for (final c in _rows)
                      ListTile(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CustomerBillsScreen(client: c),
                          ),
                        ),
                        leading: Avatar('${c['name']}'),
                        title: Text(
                          '${c['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${c['mobile'] ?? c['company'] ?? ''}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        trailing: toNum(c['outstanding_balance']) > 0
                            ? Text(
                                inr(c['outstanding_balance']),
                                style: const TextStyle(
                                  color: AppColors.warn,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : Text(
                                t('Settled'),
                                style: TextStyle(color: AppColors.success),
                              ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One customer's bills, with call and WhatsApp reminder shortcuts.
class CustomerBillsScreen extends StatefulWidget {
  const CustomerBillsScreen({super.key, required this.client});

  final Map<String, dynamic> client;

  @override
  State<CustomerBillsScreen> createState() => _CustomerBillsScreenState();
}

class _CustomerBillsScreenState extends State<CustomerBillsScreen> {
  late Map<String, dynamic> _client = Map.of(widget.client);
  List<Map<String, dynamic>> _bills = [];
  bool _loading = true;
  String? _error;

  String get _mobile =>
      '${_client['mobile'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await SessionScope.read(context).api.list('Invoice', {
        'filter.client_id': _client['id'],
        'sort_by': 'i.created_at',
        'sort_order': 'desc',
        'limit': 50,
      });
      if (mounted) {
        setState(() {
          _bills = res.rows;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  /// Opens WhatsApp with a reminder the shop owner can edit and send themselves.
  Future<void> _remind() async {
    final due = toNum(_client['outstanding_balance']);
    final shop = SessionScope.read(context).business?.name ?? 'our shop';
    final number = _mobile.length == 10 ? '91$_mobile' : _mobile;
    final text =
        'Hello ${_client['name']}, a friendly reminder that ${inr(due)} '
        'is pending at $shop. Thank you!';
    final uri = Uri.https('wa.me', '/$number', {'text': text});
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      showMessage(context, t('Could not open WhatsApp.'), error: true);
    }
  }

  int get _id => int.parse('${_client['id']}');

  Future<void> _reloadClient() async {
    try {
      final c = await SessionScope.read(context).api
          .item('Client', {'id': _id});
      if (mounted) setState(() => _client = {..._client, ...c});
    } on ApiException catch (_) {
      // The page still shows what it had.
    }
  }

  Future<void> _edit() async {
    final saved = await openCustomerForm(context, id: _id);
    if (saved != null) {
      await _reloadClient();
      if (mounted) showMessage(context, t('Customer saved'));
    }
  }

  Future<void> _newBill() async {
    await openInvoiceForm(context, client: _client);
    await _load();
  }

  void _statement() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          StatementScreen(clientId: _id, name: '${_client['name']}'),
    ),
  );

  Future<void> _remove() async {
    final ok = await confirm(
      context,
      title: t('Remove {name}?', {'name': '${_client['name']}'}),
      body: t(
        'They leave your customer list. Their old bills and payments stay. '
        'A customer with unpaid bills cannot be removed.',
      ),
      action: t('Remove'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final done = await runTask(context, 'Client', 'delete', {'id': _id});
    if (done == null || !mounted) return;
    notifyBillsChanged();
    showMessage(context, t('Customer removed'));
    nav.pop();
  }

  Future<void> _call() async {
    if (!await launchUrl(Uri(scheme: 'tel', path: _mobile)) && mounted) {
      showMessage(context, t('Could not start a call.'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _client;
    final due = toNum(c['outstanding_balance']);
    return Scaffold(
      appBar: AppBar(
        title: Text('${c['name']}'),
        actions: [
          IconButton(
            key: const Key('customer-statement'),
            tooltip: t('Statement'),
            onPressed: _statement,
            icon: const Icon(Icons.receipt_long_rounded),
          ),
          PopupMenuButton<String>(
            key: const Key('customer-menu'),
            onSelected: (v) => switch (v) {
              'edit' => _edit(),
              'bill' => _newBill(),
              'remove' => _remove(),
              _ => null,
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(t('Edit details'))),
              PopupMenuItem(value: 'bill', child: Text(t('New invoice'))),
              PopupMenuItem(
                value: 'remove',
                child: Text(
                  t('Remove customer'),
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Avatar('${c['name']}', size: 60),
                    const SizedBox(height: 10),
                    if (_mobile.isNotEmpty)
                      Text(
                        '${c['mobile']}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      due > 0
                          ? t('{amount} due', {'amount': inr(due)})
                          : t('Nothing due'),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: due > 0 ? AppColors.warn : AppColors.success,
                      ),
                    ),
                    if (_mobile.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _call,
                              icon: const Icon(Icons.call_rounded),
                              label: Text(t('Call')),
                            ),
                          ),
                          if (due > 0) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _remind,
                                icon: const Icon(Icons.chat_rounded),
                                label: Text(t('Remind')),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SectionTitle(t('Bills')),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              ErrorRetry(_error!, onRetry: _load)
            else if (_bills.isEmpty)
              EmptyNote(t('No bills for this customer yet.'))
            else
              Card(
                child: Column(
                  children: [
                    for (final b in _bills)
                      BillTile(
                        b,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                BillDetailScreen(id: int.parse('${b['id']}')),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
