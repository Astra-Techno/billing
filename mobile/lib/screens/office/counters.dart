import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';

String deviceStatusName(String s) => switch (s) {
  'pending' => t('Waiting for you'),
  'active' => t('Working'),
  'inactive' => t('Turned off'),
  _ => t('Blocked'),
};

/// Billing counters, the PCs joined to them and cashier shifts, as on the
/// web Billing counters page.
class CountersScreen extends StatefulWidget {
  const CountersScreen({super.key});

  @override
  State<CountersScreen> createState() => _CountersScreenState();
}

class _CountersScreenState extends State<CountersScreen> {
  List<Map<String, dynamic>> _counters = [];
  List<Map<String, dynamic>> _devices = [];
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _shifts = [];
  String? _code;
  bool _loading = true;
  String? _error;

  static List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? [for (final r in v) Map<String, dynamic>.from(r as Map)] : [];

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
    final api = SessionScope.read(context).api;
    try {
      final d = await api.task('BillingCounter', 'overview');
      _counters = _list(d['counters']);
      _devices = _list(d['devices']);
      _locations = _list(d['locations']);
      try {
        _shifts = await api.taskList('CashierShift', 'history');
      } on ApiException catch (_) {
        _shifts = [];
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _editCounter([Map<String, dynamic>? c]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CounterSheet(counter: c, locations: _locations),
    );
    if (saved == true) _load();
  }

  Future<void> _setCounter(Map<String, dynamic> c, bool on) async {
    if (!on) {
      final ok = await confirm(
        context,
        title: t('Turn off {name}?', {'name': '${c['name']}'}),
        body: t('PCs joined to it stop billing until you turn it on again.'),
        action: t('Turn off'),
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    final d = await runTask(context, 'BillingCounter', 'setCounterStatus', {
      'id': c['id'],
      'active': on,
    });
    if (d != null) _load();
  }

  Future<void> _pair() async {
    final d = await runTask(context, 'BillingCounter', 'startPairing', {});
    if (d == null || !mounted) return;
    setState(() => _code = '${d['pairing_code'] ?? ''}');
  }

  Future<void> _device(Map<String, dynamic> dev, String action) async {
    final name = '${dev['device_name'] ?? ''}';
    Map<String, dynamic>? done;
    switch (action) {
      case 'approve':
        final counters = _counters
            .where((c) => '${c['active']}' == '1')
            .toList();
        if (counters.isEmpty) {
          showMessage(context, t('Add a counter first.'), error: true);
          return;
        }
        final id = await showDialog<Object>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(t('Which counter is {name} for?', {'name': name})),
            children: [
              for (final c in counters)
                SimpleDialogOption(
                  key: Key('pick-counter-${c['id']}'),
                  onPressed: () => Navigator.pop(ctx, c['id']),
                  child: Text('${c['name']}'),
                ),
            ],
          ),
        );
        if (id == null || !mounted) return;
        done = await runTask(context, 'BillingCounter', 'approvePairing', {
          'device_id': dev['id'],
          'counter_id': id,
        }, done: t('{name} can bill now', {'name': name}));
      case 'reject':
        done = await runTask(context, 'BillingCounter', 'rejectPairing', {
          'device_id': dev['id'],
        }, done: t('Turned down'));
      case 'revoke':
        final ok = await confirm(
          context,
          title: t('Block {name}?', {'name': name}),
          body: t('It can never bill again unless it joins with a new code.'),
          action: t('Block'),
          danger: true,
        );
        if (!ok || !mounted) return;
        done = await runTask(context, 'BillingCounter', 'setDeviceStatus', {
          'id': dev['id'],
          'status': 'revoked',
        });
      default:
        done = await runTask(context, 'BillingCounter', 'setDeviceStatus', {
          'id': dev['id'],
          'status': action,
        });
    }
    if (done != null) _load();
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _deviceTile(Map<String, dynamic> dev) {
    final status = '${dev['status']}';
    final actions = <(String, String)>[
      if (status == 'pending') ...[
        ('approve', t('Let it bill')),
        ('reject', t('Turn down')),
      ],
      if (status == 'active') ('inactive', t('Turn off')),
      if (status == 'inactive') ('active', t('Turn on')),
      if (status != 'revoked' && status != 'pending') ('revoke', t('Block')),
    ];
    return ListTile(
      key: Key('device-${dev['id']}'),
      leading: const Icon(Icons.computer_outlined),
      title: Text('${dev['device_name'] ?? ''}'),
      subtitle: Text(
        [
          deviceStatusName(status),
          if (dev['counter_name'] != null) '${dev['counter_name']}',
          if (dev['last_seen_at'] != null)
            t('seen {date}', {'date': shortDate(dev['last_seen_at'])}),
        ].join(' · '),
      ),
      trailing: actions.isEmpty
          ? null
          : PopupMenuButton<String>(
              key: Key('device-menu-${dev['id']}'),
              onSelected: (a) => _device(dev, a),
              itemBuilder: (_) => [
                for (final (value, label) in actions)
                  PopupMenuItem(value: value, child: Text(label)),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Billing counters'))),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('counter-add'),
      onPressed: () => _editCounter(),
      icon: const Icon(Icons.add),
      label: Text(t('Add counter')),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? ErrorRetry(_error!, onRetry: _load)
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                _title(t('Counters')),
                if (_counters.isEmpty)
                  EmptyNote(t('No counters yet.'))
                else
                  Card(
                    child: Column(
                      children: [
                        for (final c in _counters)
                          ListTile(
                            key: Key('counter-${c['id']}'),
                            leading: Icon(
                              Icons.point_of_sale_outlined,
                              color: '${c['active']}' == '1'
                                  ? AppColors.primary
                                  : AppColors.muted,
                            ),
                            title: Text('${c['name']} (${c['code']})'),
                            subtitle: Text(
                              [
                                if (c['location_name'] != null)
                                  '${c['location_name']}',
                                t('{n} PCs', {
                                  'n': '${c['device_count'] ?? 0}',
                                }),
                                if ('${c['active']}' != '1') t('Turned off'),
                              ].join(' · '),
                            ),
                            onTap: () => _editCounter(c),
                            trailing: Switch(
                              key: Key('counter-on-${c['id']}'),
                              value: '${c['active']}' == '1',
                              onChanged: (v) => _setCounter(c, v),
                            ),
                          ),
                      ],
                    ),
                  ),
                _title(t('PCs at the counters')),
                Card(
                  child: Column(
                    children: [
                      for (final dev in _devices) _deviceTile(dev),
                      ListTile(
                        key: const Key('counter-pair'),
                        leading: const Icon(
                          Icons.link_rounded,
                          color: AppColors.primary,
                        ),
                        title: Text(t('Join a new PC')),
                        subtitle: Text(
                          _code == null
                              ? t(
                                  'Makes a code to type on the new PC. Works '
                                  'only on the shop\'s main PC server.',
                                )
                              : t(
                                  'Type {code} on the new PC within 10 minutes.',
                                  {'code': _code!},
                                ),
                        ),
                        onTap: _pair,
                      ),
                    ],
                  ),
                ),
                _title(t('Cashier shifts')),
                if (_shifts.isEmpty)
                  EmptyNote(t('No shifts yet.'))
                else
                  Card(
                    child: Column(
                      children: [
                        for (final s in _shifts.take(30))
                          ListTile(
                            key: Key('shift-${s['id']}'),
                            title: Text(
                              '${s['cashier_name']} · ${s['counter_name']}',
                            ),
                            subtitle: Text(
                              s['status'] == 'open'
                                  ? t('Open since {date}', {
                                      'date': shortDate(s['opened_at']),
                                    })
                                  : t(
                                      '{date}: {n} bills, cash {cash}, short or over {diff}',
                                      {
                                        'date': shortDate(s['opened_at']),
                                        'n': '${s['invoice_count'] ?? 0}',
                                        'cash': inr(s['cash_sales']),
                                        'diff': inr(s['cash_variance']),
                                      },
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

class _CounterSheet extends StatefulWidget {
  const _CounterSheet({this.counter, required this.locations});

  final Map<String, dynamic>? counter;
  final List<Map<String, dynamic>> locations;

  @override
  State<_CounterSheet> createState() => _CounterSheetState();
}

class _CounterSheetState extends State<_CounterSheet> {
  late final _name = TextEditingController(
    text: '${widget.counter?['name'] ?? ''}',
  );
  late final _code = TextEditingController(
    text: '${widget.counter?['code'] ?? ''}',
  );
  late final _prefix = TextEditingController(
    text: '${widget.counter?['invoice_prefix'] ?? ''}',
  );
  late int? _place = int.tryParse('${widget.counter?['location_id'] ?? ''}');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _prefix.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final code = _code.text.trim().toUpperCase();
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t('Give the counter a name.'));
      return;
    }
    if (code.isNotEmpty && !RegExp(r'^[A-Z0-9_-]{1,20}$').hasMatch(code)) {
      setState(
        () => _error = t('The code can have only letters, numbers, - and _.'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api
          .task('BillingCounter', 'saveCounter', {
            'id': ?widget.counter?['id'],
            'name': _name.text.trim(),
            'code': code,
            'location_id': _place,
            'invoice_prefix': _prefix.text.trim().toUpperCase(),
          });
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      16,
      16,
      16 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.counter == null ? t('Add counter') : t('Change counter'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        TextInput(
          t('Name'),
          _name,
          key: const Key('counter-name'),
          hint: t('For example, Counter 1'),
        ),
        TextInput(
          t('Short code'),
          _code,
          key: const Key('counter-code'),
          capitalization: TextCapitalization.characters,
          hint: t('Left empty, one is made for you'),
        ),
        if (widget.locations.isNotEmpty)
          ChoiceInput<int>(
            t('Shop'),
            _place,
            [
              for (final l in widget.locations)
                (int.tryParse('${l['id']}') ?? 0, '${l['name']}'),
            ],
            key: const Key('counter-place'),
            onChanged: (v) => setState(() => _place = v),
          ),
        TextInput(
          t('Bill numbers start with'),
          _prefix,
          key: const Key('counter-prefix'),
          capitalization: TextCapitalization.characters,
          hint: t('Left empty, the shop\'s usual start is used'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('counter-save'),
          onPressed: _busy ? null : _save,
          child: Text(t('Save')),
        ),
      ],
    ),
  );
}
