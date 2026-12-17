import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'bill_detail_screen.dart';
import 'setup_checklist.dart';
import 'waiting_bills_screen.dart';
import '../core/strings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenTab,
    required this.onNewBill,
  });

  final void Function(int tab) onOpenTab;
  final VoidCallback onNewBill;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic> _stats = {};
  double _todaySales = 0;
  int _todayCount = 0;
  List<Map<String, dynamic>> _recent = [];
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
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _error = null);
    try {
      final d = today();
      final session = SessionScope.read(context);
      session.shift.refresh(api).catchError((_) {});
      final results = await Future.wait([
        api.list('Dashboard:stats'),
        _today(api, d),
        api.list('Invoice', {
          'sort_by': 'i.created_at',
          'sort_order': 'desc',
          'limit': 6,
        }),
      ]);
      final day = results[1] as ({double total, int count, bool fromServer});
      final stats =
          results[0] as ({List<Map<String, dynamic>> rows, int total});
      final recent =
          results[2] as ({List<Map<String, dynamic>> rows, int total});
      session.dayTotals.value = day.fromServer;
      if (!mounted) return;
      setState(() {
        _stats = stats.rows.isNotEmpty ? stats.rows.first : {};
        _todaySales = day.total;
        _todayCount = day.count;
        _recent = recent.rows;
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

  /// Today's sales from `Dashboard:today`, or, on a server without it
  /// (403/404), by adding up today's bills as before.
  Future<({double total, int count, bool fromServer})> _today(
    ApiClient api,
    String d,
  ) async {
    try {
      final res = await api.list('Dashboard:today', {'filter.date': d});
      final row = res.rows.isNotEmpty ? res.rows.first : <String, dynamic>{};
      return (
        total: toNum(row['total_sales']),
        count: toNum(row['bill_count']).toInt(),
        fromServer: true,
      );
    } on ApiException catch (e) {
      if (e.status != 403 && e.status != 404) rethrow;
    }
    final res = await api.list('Invoice', {
      'filter.from_date': d,
      'filter.to_date': d,
      'limit': 1000,
    });
    final todays = res.rows.where(
      (b) => b['status'] != 'draft' && b['status'] != 'cancelled',
    );
    return (
      total: todays.fold(0.0, (s, b) => s + toNum(b['total'])),
      count: todays.length,
      fromServer: false,
    );
  }

  void _openBills(String filter) {
    billsFilterRequest.value = filter;
    widget.onOpenTab(1);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final shop = session.business?.name ?? t('Your shop');
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                Avatar(shop, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          greeting(),
                          if (session.firstName.isNotEmpty) session.firstName,
                        ].join(', '),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        shop,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: t('Refresh'),
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ListenableBuilder(
              listenable: session.offline,
              builder: (context, _) => session.offline.bills.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _WaitingCard(
                        count: session.offline.bills.length,
                        total: session.offline.total,
                        failed: session.offline.bills.any((b) => b.failed),
                        sending: session.offline.syncing,
                      ),
                    ),
            ),
            if (_error != null && _recent.isEmpty)
              ErrorRetry(_error!, onRetry: _load)
            else ...[
              _SalesCard(
                loading: _loading,
                today: _todaySales,
                count: _todayCount,
                month: toNum(_stats['total_paid_month']),
              ),
              const SizedBox(height: 12),
              _CollectCard(
                outstanding: toNum(_stats['total_outstanding']),
                overdue: int.tryParse('${_stats['overdue_count'] ?? 0}') ?? 0,
                onTap: () => _openBills('unpaid'),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _Action(
                    icon: Icons.add_rounded,
                    label: t('New bill'),
                    onTap: widget.onNewBill,
                    primary: true,
                  ),
                  _Action(
                    icon: Icons.schedule_rounded,
                    label: t('Overdue'),
                    onTap: () => _openBills('overdue'),
                  ),
                  _Action(
                    icon: Icons.people_alt_outlined,
                    label: t('Customers'),
                    onTap: () => widget.onOpenTab(2),
                  ),
                  _Action(
                    icon: Icons.edit_note_rounded,
                    label: t('Drafts'),
                    onTap: () => _openBills('draft'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const SetupChecklist(),
              SectionTitle(
                t('Recent bills'),
                action: t('See all'),
                onAction: () => _openBills('all'),
              ),
              Card(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _recent.isEmpty
                    ? EmptyNote(
                        t('No bills yet. Tap New bill to make your first one.'),
                      )
                    : Column(
                        children: [
                          for (final b in _recent)
                            BillTile(
                              b,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => BillDetailScreen(
                                    id: int.parse('${b['id']}'),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Sales kept on the phone while offline, with a way to send them now.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({
    required this.count,
    required this.total,
    required this.failed,
    required this.sending,
  });

  final int count;
  final double total;
  final bool failed;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('waiting-sales'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const WaitingBillsScreen())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: failed ? AppColors.dangerSoft : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  failed
                      ? Icons.error_outline_rounded
                      : Icons.cloud_upload_outlined,
                  color: failed ? AppColors.danger : AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plural(
                        count,
                        '{n} sale on this phone',
                        '{n} sales on this phone',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      failed
                          ? t('One needs a look before it can be sent')
                          : t('{amount} waiting for internet', {
                              'amount': inr(total),
                            }),
                      style: TextStyle(
                        color: failed ? AppColors.danger : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: sending ? null : () => sendWaitingBills(context),
                child: Text(sending ? t('Sending…') : t('Send now')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SalesCard extends StatelessWidget {
  const _SalesCard({
    required this.loading,
    required this.today,
    required this.count,
    required this.month,
  });

  final bool loading;
  final double today;
  final int count;
  final double month;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF4A63F0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t("Today's sales"),
            style: TextStyle(color: Color(0xFFDCE2FF), fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            loading ? '…' : inr(today),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            loading ? ' ' : plural(count, '{n} bill today', '{n} bills today'),
            style: const TextStyle(color: Color(0xFFDCE2FF)),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0x26FFFFFF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.trending_up_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Collected this month: {amount}', {
                      'amount': loading ? '…' : inr(month),
                    }),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectCard extends StatelessWidget {
  const _CollectCard({
    required this.outstanding,
    required this.overdue,
    required this.onTap,
  });

  final double outstanding;
  final int overdue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.warnSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: AppColors.warn,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('{amount} to collect', {'amount': inr(outstanding)}),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      overdue > 0
                          ? plural(
                              overdue,
                              '{n} bill is overdue',
                              '{n} bills are overdue',
                            )
                          : t('Nothing overdue'),
                      style: TextStyle(
                        color: overdue > 0 ? AppColors.danger : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: primary ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: primary ? null : Border.all(color: AppColors.line),
                ),
                child: Icon(
                  icon,
                  color: primary ? Colors.white : AppColors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
