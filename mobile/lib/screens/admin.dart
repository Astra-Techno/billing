import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/strings.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/form_bits.dart';

/// The platform admin pages, for super admins only, as on the web Admin
/// pages: every shop, every user and desktop licences.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: Text(t('Admin')),
        bottom: TabBar(
          tabs: [
            Tab(key: const Key('admin-tab-shops'), text: t('Shops')),
            Tab(key: const Key('admin-tab-users'), text: t('Users')),
            Tab(key: const Key('admin-tab-desktop'), text: t('Desktop')),
          ],
        ),
      ),
      body: const TabBarView(
        children: [_ShopsTab(), _UsersTab(), _DesktopTab()],
      ),
    ),
  );
}

/// Loads one admin list and shows it, with a search box.
abstract class _AdminListState<W extends StatefulWidget> extends State<W> {
  List<Map<String, dynamic>> rows = [];
  bool loading = true;
  String? error;
  final search = TextEditingController();

  Future<List<Map<String, dynamic>>> fetch(ApiClient api);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      rows = await fetch(SessionScope.read(context).api);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (mounted) setState(() => loading = false);
  }

  bool matches(Map<String, dynamic> r, List<String> fields) {
    final q = search.text.trim().toLowerCase();
    return q.isEmpty ||
        fields.any((f) => '${r[f] ?? ''}'.toLowerCase().contains(q));
  }

  Widget page({required Widget top, required List<Widget> tiles}) => loading
      ? const Center(child: CircularProgressIndicator())
      : error != null
      ? ErrorRetry(error!, onRetry: load)
      : RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              top,
              const SizedBox(height: 8),
              if (tiles.isEmpty)
                EmptyNote(t('Nothing found.'))
              else
                Card(child: Column(children: tiles)),
            ],
          ),
        );

  Widget searchBox(String key) => TextField(
    key: Key(key),
    controller: search,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search_rounded),
      hintText: t('Search'),
    ),
    onChanged: (_) => setState(() {}),
  );

  Widget activeSwitch(
    String key,
    Map<String, dynamic> r,
    String task,
    String idField,
    String name,
  ) {
    final on = '${r['active']}' == '1' || r['active'] == true;
    return Switch(
      key: Key(key),
      value: on,
      onChanged: (_) async {
        if (on) {
          final ok = await confirm(
            context,
            title: t('Suspend {name}?', {'name': name}),
            body: t('They can no longer sign in until you turn this on again.'),
            action: t('Suspend'),
            danger: true,
          );
          if (!ok || !mounted) return;
        }
        final d = await runTask(context, 'Admin', task, {idField: r['id']});
        if (d != null && mounted) setState(() => r['active'] = d['active']);
      },
    );
  }
}

class _ShopsTab extends StatefulWidget {
  const _ShopsTab();

  @override
  State<_ShopsTab> createState() => _ShopsTabState();
}

class _ShopsTabState extends _AdminListState<_ShopsTab> {
  Map<String, dynamic> _stats = {};

  @override
  Future<List<Map<String, dynamic>>> fetch(ApiClient api) async {
    try {
      _stats = await api.task('Admin', 'stats');
    } on ApiException catch (_) {}
    return api.taskList('Admin', 'businesses');
  }

  Widget _stat(String label, String value) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => page(
    top: Column(
      children: [
        Row(
          children: [
            _stat(t('Shops'), '${_stats['total_businesses'] ?? '-'}'),
            _stat(t('Users'), '${_stats['total_users'] ?? '-'}'),
          ],
        ),
        Row(
          children: [
            _stat(t('Bills'), '${_stats['total_invoices'] ?? '-'}'),
            _stat(t('Billed'), inr(_stats['total_billed'])),
          ],
        ),
        const SizedBox(height: 8),
        searchBox('admin-shop-search'),
      ],
    ),
    tiles: [
      for (final b in rows)
        if (matches(b, ['name', 'owner_name', 'owner_email', 'mobile']))
          ListTile(
            key: Key('admin-shop-${b['id']}'),
            title: Text('${b['name']}'),
            subtitle: Text(
              [
                if (b['owner_name'] != null) '${b['owner_name']}',
                t('{n} bills', {'n': '${b['invoice_count'] ?? 0}'}),
              ].join(' · '),
            ),
            trailing: activeSwitch(
              'admin-shop-on-${b['id']}',
              b,
              'toggleBusiness',
              'business_id',
              '${b['name']}',
            ),
          ),
    ],
  );
}

class _UsersTab extends StatefulWidget {
  const _UsersTab();

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends _AdminListState<_UsersTab> {
  @override
  Future<List<Map<String, dynamic>>> fetch(ApiClient api) =>
      api.taskList('Admin', 'users');

  @override
  Widget build(BuildContext context) => page(
    top: searchBox('admin-user-search'),
    tiles: [
      for (final u in rows)
        if (matches(u, ['name', 'email', 'mobile']))
          ListTile(
            key: Key('admin-user-${u['id']}'),
            leading: Avatar('${u['name']}'),
            title: Text('${u['name']}'),
            subtitle: Text(
              [
                '${u['email']}',
                t('{n} shops', {'n': '${u['business_count'] ?? 0}'}),
                if ('${u['is_super_admin']}' == '1') t('Admin'),
              ].join(' · '),
            ),
            trailing: activeSwitch(
              'admin-user-on-${u['id']}',
              u,
              'toggleUser',
              'user_id',
              '${u['name']}',
            ),
          ),
    ],
  );
}

String licenceStatusName(String s) => switch (s) {
  'pending' => t('Waiting for you'),
  'approved' => t('Approved'),
  'rejected' => t('Turned down'),
  'expired' => t('Expired'),
  'active' => t('Working'),
  'suspended' => t('Suspended'),
  _ => t('Blocked'),
};

class _DesktopTab extends StatefulWidget {
  const _DesktopTab();

  @override
  State<_DesktopTab> createState() => _DesktopTabState();
}

class _DesktopTabState extends _AdminListState<_DesktopTab> {
  List<Map<String, dynamic>> _licences = [];

  @override
  Future<List<Map<String, dynamic>>> fetch(ApiClient api) async {
    _licences = await api.taskList('Admin', 'desktopLicenses');
    return api.taskList('Admin', 'desktopActivationRequests');
  }

  static String _who(dynamic company, dynamic user) {
    final c = company is Map ? company['name'] : null;
    final u = user is Map ? user['name'] : null;
    final e = user is Map ? user['email'] : null;
    return [
      if (c != null && '$c'.isNotEmpty) '$c',
      if (u != null && '$u'.isNotEmpty) '$u',
      if (e != null && '$e'.isNotEmpty) '$e',
    ].join(' · ');
  }

  Future<String?> _reason(String title) => showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(title: title),
  );

  Future<void> _approve(Map<String, dynamic> r) async {
    final years = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(t('Approve for how many years?')),
        children: [
          for (final y in const [1, 2, 3, 5, 10])
            SimpleDialogOption(
              key: Key('years-$y'),
              onPressed: () => Navigator.pop(ctx, y),
              child: Text(
                y == 1 ? t('1 year') : t('{n} years', {'n': '$y'}),
                style: TextStyle(
                  fontWeight: y == (r['requested_years'] ?? 1)
                      ? FontWeight.w700
                      : FontWeight.normal,
                ),
              ),
            ),
        ],
      ),
    );
    if (years == null || !mounted) return;
    final d = await runTask(context, 'Admin', 'approveDesktopActivation', {
      'request_id': r['id'],
      'years': years,
    }, done: t('Approved'));
    if (d != null) load();
  }

  Future<void> _reject(Map<String, dynamic> r) async {
    final why = await _reason(t('Why are you turning it down?'));
    if (why == null || !mounted) return;
    final d = await runTask(context, 'Admin', 'rejectDesktopActivation', {
      'request_id': r['id'],
      'reason': why,
    }, done: t('Turned down'));
    if (d != null) load();
  }

  Future<void> _setLicence(Map<String, dynamic> l, String status) async {
    String? why;
    if (status != 'active') {
      why = await _reason(
        status == 'revoked'
            ? t('Why are you blocking this licence for good?')
            : t('Why are you suspending this licence?'),
      );
      if (why == null) return;
    }
    if (!mounted) return;
    final d = await runTask(context, 'Admin', 'setDesktopLicenseStatus', {
      'license_id': l['id'],
      'status': status,
      'reason': ?why,
    }, done: t('Saved'));
    if (d != null) load();
  }

  @override
  Widget build(BuildContext context) {
    final pending = rows.where((r) => r['status'] == 'pending').toList();
    return page(
      top: searchBox('admin-desktop-search'),
      tiles: [
        for (final r in pending)
          if (matches({'who': _who(r['company'], r['user'])}, ['who']))
            ListTile(
              key: Key('desktop-request-${r['id']}'),
              leading: const Icon(Icons.hourglass_top_rounded),
              title: Text(
                _who(r['company'], r['user']).isEmpty
                    ? t('New request')
                    : _who(r['company'], r['user']),
              ),
              subtitle: Text(
                r['type'] == 'trial'
                    ? t('Wants a trial')
                    : t('Wants {n} years', {
                        'n': '${r['requested_years'] ?? 1}',
                      }),
              ),
              trailing: PopupMenuButton<String>(
                key: Key('desktop-request-menu-${r['id']}'),
                onSelected: (a) => a == 'approve' ? _approve(r) : _reject(r),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'approve', child: Text(t('Approve'))),
                  PopupMenuItem(value: 'reject', child: Text(t('Turn down'))),
                ],
              ),
            ),
        for (final l in _licences)
          if (matches(
            {
              'who': _who(
                l['customer'] is Map ? l['customer']['company'] : null,
                l['customer'] is Map ? l['customer']['user'] : null,
              ),
            },
            ['who'],
          ))
            ListTile(
              key: Key('desktop-licence-${l['id']}'),
              leading: const Icon(Icons.verified_outlined),
              title: Text(
                _who(
                  l['customer'] is Map ? l['customer']['company'] : null,
                  l['customer'] is Map ? l['customer']['user'] : null,
                ),
              ),
              subtitle: Text(
                [
                  licenceStatusName('${l['status']}'),
                  if (l['license_type'] == 'trial') t('Trial'),
                  if (l['expires_at'] != null)
                    t('ends {date}', {'date': shortDate(l['expires_at'])}),
                ].join(' · '),
              ),
              trailing: PopupMenuButton<String>(
                key: Key('desktop-licence-menu-${l['id']}'),
                onSelected: (s) => _setLicence(l, s),
                itemBuilder: (_) => [
                  if (l['status'] != 'active')
                    PopupMenuItem(value: 'active', child: Text(t('Turn on'))),
                  if (l['status'] == 'active')
                    PopupMenuItem(
                      value: 'suspended',
                      child: Text(t('Suspend')),
                    ),
                  if (l['status'] != 'revoked')
                    PopupMenuItem(value: 'revoked', child: Text(t('Block'))),
                ],
              ),
            ),
      ],
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title});

  final String title;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _why = TextEditingController();

  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextInput(
      t('Reason'),
      _why,
      key: const Key('reason-text'),
      maxLines: 3,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancel')),
      ),
      FilledButton(
        key: const Key('reason-save'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: () {
          final text = _why.text.trim();
          if (text.isNotEmpty) Navigator.pop(context, text);
        },
        child: Text(t('Done')),
      ),
    ],
  );
}
