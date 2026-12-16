import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../account.dart';
import '../more_screen.dart';

/// The pages a member can be let into, as the web Team settings list them.
/// Each is (key, has add/change/delete rights).
const pageKeys = [
  ('dashboard', false),
  ('invoices', true),
  ('quotes', true),
  ('clients', true),
  ('products', true),
  ('inventory', true),
  ('payments', false),
  ('expenses', true),
  ('credit_notes', true),
  ('purchases', true),
  ('purchase_orders', true),
  ('delivery_challans', true),
  ('timesheets', true),
  ('payroll', true),
  ('reports', false),
  ('gst', false),
];

String pageName(String key) => switch (key) {
  'dashboard' => t('Home page'),
  'invoices' => t('Bills'),
  'quotes' => t('Quotes'),
  'clients' => t('Customers'),
  'products' => t('Items'),
  'inventory' => t('Stock'),
  'payments' => t('Payments'),
  'expenses' => t('Expenses'),
  'credit_notes' => t('Credit notes'),
  'purchases' => t('Purchase bills'),
  'purchase_orders' => t('Purchase orders'),
  'delivery_challans' => t('Delivery challans'),
  'timesheets' => t('Timesheets'),
  'payroll' => t('Salaries'),
  'reports' => t('Reports'),
  _ => t('GST returns'),
};

List<(String, String)> memberRoles() => [
  ('staff', t('Staff')),
  ('accountant', t('Accountant')),
  ('admin', t('Admin')),
];

/// What a role means, in a line.
String roleNote(String role) => switch (role) {
  'admin' => t('Admins can see and change everything, settings included.'),
  'accountant' => t('Accountants see the pages you tick below.'),
  _ => t('Staff see the pages you tick below.'),
};

/// Who can sign in to the shop, as on the web Team settings.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await SessionScope.read(context).api.task('Staff', 'list');
      final rows = d['members'];
      _members = rows is List
          ? [for (final r in rows) Map<String, dynamic>.from(r as Map)]
          : [];
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => screen));
    if (changed == true) _load();
  }

  Future<void> _remove(Map<String, dynamic> m) async {
    final ok = await confirm(
      context,
      title: t('Remove {name}?', {'name': '${m['name']}'}),
      body: t(
        'They can no longer sign in to this shop. Their bills and other '
        'work stay.',
      ),
      action: t('Remove'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final d = await runTask(context, 'Staff', 'remove', {
      'user_id': m['id'],
    }, done: t('Removed'));
    if (d != null) _load();
  }

  Future<void> _invite() async {
    final made = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _InviteDialog(),
    );
    if (made == null || !mounted) return;
    final token = '${made['invitation_token'] ?? ''}';
    final web = MoreScreen.webAppFor(SessionScope.read(context).api.baseUrl);
    final link = web.resolve('accept-invite/$token').toString();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Invite link ready')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                'Send this link to {email}. It works once, for that email, '
                'and nothing is sent until you share it.',
                {'email': '${made['email'] ?? ''}'},
              ),
            ),
            const SizedBox(height: 10),
            SelectableText(
              link,
              key: const Key('invite-link-text'),
              style: const TextStyle(color: AppColors.primary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Close')),
          ),
          FilledButton(
            key: const Key('invite-share'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () {
              Navigator.pop(ctx);
              SharePlus.instance.share(
                ShareParams(
                  text: t('Join my shop on AI Billing: {link}', {'link': link}),
                ),
              );
            },
            child: Text(t('Share')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = SessionScope.read(context).userName;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Team')),
        actions: [
          IconButton(
            key: const Key('team-invite'),
            tooltip: t('Invite by link'),
            icon: const Icon(Icons.link_rounded),
            onPressed: _invite,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('team-add'),
        onPressed: () => _open(const MemberScreen()),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: Text(t('Add member')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorRetry(_error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                Card(
                  child: Column(
                    children: [
                      for (final m in _members)
                        ListTile(
                          key: Key('member-${m['id']}'),
                          leading: Avatar('${m['name']}'),
                          title: Text('${m['name']}'),
                          subtitle: Text(
                            '${roleName('${m['role']}')} · ${m['email']}',
                          ),
                          onTap: m['role'] == 'owner' || m['name'] == me
                              ? null
                              : () => _open(MemberScreen(member: m)),
                          trailing: m['role'] == 'owner' || m['name'] == me
                              ? null
                              : IconButton(
                                  key: Key('member-remove-${m['id']}'),
                                  tooltip: t('Remove'),
                                  icon: const Icon(
                                    Icons.person_remove_outlined,
                                  ),
                                  onPressed: () => _remove(m),
                                ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'Add a member with a password you give them, or invite '
                    'them by link so they set their own.',
                  ),
                  style: const TextStyle(color: AppColors.muted),
                ),
              ],
            ),
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();
  String _role = 'staff';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = t('Enter their email address.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final d = await SessionScope.read(context).api
          .task('Business', 'inviteMember', {'email': email, 'role': _role});
      nav.pop({'email': email, ...d});
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Invite by link')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FormError(_error),
        TextInput(
          t('Their email'),
          _email,
          key: const Key('invite-email'),
          keyboard: TextInputType.emailAddress,
          capitalization: TextCapitalization.none,
        ),
        ChoiceInput<String>(
          t('Role'),
          _role,
          memberRoles(),
          key: const Key('invite-role'),
          onChanged: (v) => setState(() => _role = v ?? _role),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancel')),
      ),
      FilledButton(
        key: const Key('invite-make'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: _busy ? null : _make,
        child: Text(t('Make link')),
      ),
    ],
  );
}

/// Adds a member, or changes a member's role, pages and shops.
class MemberScreen extends StatefulWidget {
  const MemberScreen({super.key, this.member});

  final Map<String, dynamic>? member;

  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late String _role = '${widget.member?['role'] ?? 'staff'}';
  late final Set<String> _perms = {
    ...?(widget.member == null
        ? const ['dashboard', 'invoices']
        : (widget.member!['permissions'] as List?)?.map((e) => '$e')),
  };
  late final Set<int> _places = {
    ...?(widget.member?['location_ids'] as List?)?.map(
      (e) => int.tryParse('$e') ?? 0,
    ),
  };
  List<Map<String, dynamic>> _locations = [];
  bool _busy = false;
  String? _error;

  bool get _editing => widget.member != null;

  @override
  void initState() {
    super.initState();
    _loadPlaces();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadPlaces() async {
    try {
      final d = await SessionScope.read(context).api
          .task('Inventory', 'overview');
      final rows = d['locations'];
      if (rows is List && mounted) {
        setState(
          () => _locations = [
            for (final r in rows)
              if ('${(r as Map)['active'] ?? 1}' != '0')
                Map<String, dynamic>.from(r),
          ],
        );
      }
    } on ApiException catch (_) {
      // Without the list the member simply works in every shop.
    }
  }

  void _togglePage(String key, bool on) => setState(() {
    if (on) {
      _perms.add(key);
    } else {
      _perms.removeWhere((p) => p == key || p.startsWith('$key.'));
    }
  });

  void _toggleRight(String key, String right, bool on) => setState(() {
    if (on) {
      _perms
        ..add(key)
        ..add('$key.$right');
    } else {
      _perms.remove('$key.$right');
    }
  });

  Future<void> _save() async {
    if (!_editing) {
      if (_name.text.trim().length < 2 || !_email.text.contains('@')) {
        setState(() => _error = t('Enter their name and email.'));
        return;
      }
      if (_password.text.length < 6) {
        setState(
          () => _error = t('Give them a password of at least 6 characters.'),
        );
        return;
      }
    }
    if (_role != 'admin' && _perms.isEmpty) {
      setState(() => _error = t('Tick at least one page they can see.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final perms = _role == 'admin' ? <String>[] : _perms.toList();
    final places = _places.isEmpty ? null : _places.toList();
    try {
      final api = SessionScope.read(context).api;
      if (_editing) {
        await api.task('Staff', 'updateRole', {
          'user_id': widget.member!['id'],
          'role': _role,
          'permissions': perms,
          'location_ids': places,
        });
      } else {
        await api.task('Staff', 'create', {
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'password': _password.text,
          'role': _role,
          'permissions': perms,
          'location_ids': ?places,
        });
      }
      if (mounted) showMessage(context, t('Saved'));
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _rightName(String right) => switch (right) {
    'create' => t('Add'),
    'edit' => t('Change'),
    _ => t('Delete'),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_editing ? '${widget.member!['name']}' : t('Add member')),
    ),
    bottomNavigationBar: SaveBar(
      label: _editing ? t('Save') : t('Add member'),
      busy: _busy,
      onPressed: _save,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FormError(_error),
        if (!_editing)
          FormSection(
            children: [
              TextInput(
                t('Name'),
                _name,
                key: const Key('member-name'),
                capitalization: TextCapitalization.words,
              ),
              TextInput(
                t('Email'),
                _email,
                key: const Key('member-email'),
                keyboard: TextInputType.emailAddress,
                capitalization: TextCapitalization.none,
              ),
              PasswordInput(
                t('Password for them'),
                _password,
                key: const Key('member-password'),
                hint: t('At least 6 characters. Tell it to them yourself.'),
              ),
            ],
          ),
        FormSection(
          children: [
            ChoiceInput<String>(
              t('Role'),
              _role,
              memberRoles(),
              key: const Key('member-role'),
              onChanged: (v) => setState(() => _role = v ?? _role),
            ),
            Text(
              roleNote(_role),
              style: const TextStyle(color: AppColors.muted),
            ),
          ],
        ),
        if (_role != 'admin')
          FormSection(
            title: t('Pages they can see'),
            children: [
              for (final (key, rights) in pageKeys) ...[
                CheckboxListTile(
                  key: Key('perm-$key'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(pageName(key)),
                  value: _perms.contains(key),
                  onChanged: (v) => _togglePage(key, v ?? false),
                ),
                if (rights && _perms.contains(key))
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 6),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final right in const ['create', 'edit', 'delete'])
                          FilterChip(
                            key: Key('perm-$key.$right'),
                            label: Text(_rightName(right)),
                            selected: _perms.contains('$key.$right'),
                            onSelected: (v) => _toggleRight(key, right, v),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        if (_locations.length > 1)
          FormSection(
            title: t('Shops they work in'),
            children: [
              Text(
                t('Tick none to let them work in every shop.'),
                style: const TextStyle(color: AppColors.muted),
              ),
              for (final l in _locations)
                CheckboxListTile(
                  key: Key('place-${l['id']}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('${l['name']}'),
                  value: _places.contains(int.tryParse('${l['id']}')),
                  onChanged: (v) => setState(() {
                    final id = int.tryParse('${l['id']}') ?? 0;
                    v == true ? _places.add(id) : _places.remove(id);
                  }),
                ),
            ],
          ),
      ],
    ),
  );
}
