import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import 'doc_list.dart';
import 'money_bits.dart';

/// Hours worked. Owners and admins see everyone's and approve them; other
/// members see and log their own, as on the web Timesheets page.
class TimesheetsScreen extends StatefulWidget {
  const TimesheetsScreen({super.key});

  @override
  State<TimesheetsScreen> createState() => _TimesheetsScreenState();
}

class _TimesheetsScreenState extends State<TimesheetsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _status;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _seq = 0;

  bool get _manager {
    final role = SessionScope.read(context).business?.role;
    return role == 'owner' || role == 'admin';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final (from, to) = monthRange(_month);
    try {
      final res = await SessionScope.read(context).api
          .list(_manager ? 'Timesheet' : 'Timesheet:my', {
            'limit': 500,
            'sort_by': 't.work_date',
            'sort_order': 'desc',
            'filter.from_date': from,
            'filter.to_date': to,
            'filter.status': ?_status,
          });
      if (!mounted || seq != _seq) return;
      setState(() => _rows = res.rows);
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _open([Map<String, dynamic>? entry]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TimesheetFormScreen(entry: entry, manager: _manager),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _decide(Map<String, dynamic> r, String method) async {
    setState(() => _busy = true);
    final data = await runTask(context, 'Timesheet', method, {
      'id': r['id'],
    }, done: method == 'approve' ? t('Approved') : t('Rejected'));
    if (mounted) setState(() => _busy = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _approveAll(List<Map<String, dynamic>> pending) async {
    final ok = await confirm(
      context,
      title: t('Approve {n} entries?', {'n': pending.length}),
      body: t('Every waiting entry shown for {month} is approved.', {
        'month': monthLabel(_month),
      }),
      action: t('Approve all'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final data = await runTask(context, 'Timesheet', 'bulkApprove', {
      'ids': [for (final r in pending) r['id']],
    }, done: t('Entries approved'));
    if (mounted) setState(() => _busy = false);
    if (data != null && mounted) await _load();
  }

  bool _canChange(Map<String, dynamic> r) =>
      _manager ||
      (r['status'] == 'pending' &&
          '${r['work_date'] ?? ''}'.startsWith(today()));

  @override
  Widget build(BuildContext context) {
    final hours = _rows.fold<double>(0, (s, r) => s + toNum(r['hours']));
    final pending = _rows.where((r) => r['status'] == 'pending').toList();
    final manager = _manager;
    return Scaffold(
      appBar: AppBar(title: Text(t('Timesheets'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('ts-add'),
        onPressed: () => _open(),
        icon: const Icon(Icons.more_time_rounded),
        label: Text(t('Log time')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            MonthBar(
              month: _month,
              onChanged: (m) {
                setState(() => _month = m);
                _load();
              },
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final (key, label) in [
                  (null, t('All')),
                  ('pending', t('Waiting')),
                  ('approved', t('Approved')),
                  ('rejected', t('Rejected')),
                ])
                  ChoiceChip(
                    key: Key('ts-filter-${key ?? 'all'}'),
                    label: Text(label),
                    selected: _status == key,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _status = key);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null)
              ErrorRetry(_error!, onRetry: _load)
            else if (_loading && _rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_rows.isEmpty)
              EmptyNote(
                t('No hours logged in {month}.', {'month': monthLabel(_month)}),
              )
            else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Figure(
                          t('Hours'),
                          plainNumber(double.parse(hours.toStringAsFixed(2))),
                        ),
                      ),
                      Expanded(
                        child: Figure(t('Waiting'), '${pending.length}'),
                      ),
                    ],
                  ),
                ),
              ),
              if (manager && pending.length > 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const Key('ts-approve-all'),
                    onPressed: _busy ? null : () => _approveAll(pending),
                    icon: const Icon(Icons.done_all_rounded),
                    label: Text(t('Approve all waiting')),
                  ),
                ),
              Card(
                child: Column(
                  children: [for (final r in _rows) _tile(r, manager)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tile(Map<String, dynamic> r, bool manager) {
    final pending = r['status'] == 'pending';
    return Column(
      children: [
        ListTile(
          key: Key('ts-${r['id']}'),
          onTap: _canChange(r) ? () => _open(r) : null,
          title: Text(
            '${r['description'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            [
              if (manager) '${r['user_name'] ?? ''}',
              shortDate(r['work_date']),
              '${r['project'] ?? ''}',
            ].where((s) => s.isNotEmpty).join(' · '),
            style: const TextStyle(color: AppColors.muted),
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                t('{h} h', {'h': plainNumber(toNum(r['hours']))}),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              DocStatus('${r['status'] ?? ''}'),
            ],
          ),
        ),
        if (manager && pending)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: Key('ts-reject-${r['id']}'),
                  onPressed: _busy ? null : () => _decide(r, 'reject'),
                  child: Text(t('Reject')),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  key: Key('ts-approve-${r['id']}'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: _busy ? null : () => _decide(r, 'approve'),
                  child: Text(t('Approve')),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Logs or changes hours. Staff can only log today's; owners and admins
/// can pick any day.
class TimesheetFormScreen extends StatefulWidget {
  const TimesheetFormScreen({super.key, this.entry, this.manager = false});

  final Map<String, dynamic>? entry;
  final bool manager;

  @override
  State<TimesheetFormScreen> createState() => _TimesheetFormState();
}

class _TimesheetFormState extends State<TimesheetFormScreen> {
  late final _hours = TextEditingController(
    text: widget.entry == null
        ? ''
        : plainNumber(toNum(widget.entry!['hours'])),
  );
  late final _desc = TextEditingController(
    text: '${widget.entry?['description'] ?? ''}',
  );
  late final _project = TextEditingController(
    text: '${widget.entry?['project'] ?? ''}',
  );
  late String _date = '${widget.entry?['work_date'] ?? today()}'
      .split(' ')
      .first;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.entry != null;

  @override
  void dispose() {
    _hours.dispose();
    _desc.dispose();
    _project.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final hours = parseAmount(_hours.text);
    String? problem;
    if (hours < 0.25 || hours > 24) {
      problem = t('Hours must be between 0.25 and 24.');
    } else if (_desc.text.trim().isEmpty) {
      problem = t('Say what you worked on.');
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api
          .task('Timesheet', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.entry!['id'],
            'work_date': _date,
            'hours': hours,
            'description': _desc.text.trim(),
            'project': _project.text.trim(),
          });
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this entry?'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final data = await runTask(context, 'Timesheet', 'delete', {
      'id': widget.entry!['id'],
    }, done: t('Entry deleted'));
    if (data != null) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_editing ? t('Change entry') : t('Log time')),
      actions: [
        if (_editing)
          IconButton(
            key: const Key('ts-delete'),
            tooltip: t('Delete'),
            onPressed: _saving ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    ),
    bottomNavigationBar: SaveBar(
      label: t('Save'),
      busy: _saving,
      onPressed: _save,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FormError(_error),
        FormSection(
          children: [
            if (widget.manager)
              DateInput(
                t('Date'),
                _date,
                onChanged: (d) => setState(() => _date = d),
              )
            else
              InfoRow(t('Date'), shortDate(_date)),
            TextInput(
              t('Hours'),
              _hours,
              key: const Key('ts-hours'),
              keyboard: moneyKeyboard,
            ),
            TextInput(
              t('What did you work on?'),
              _desc,
              key: const Key('ts-desc'),
              maxLines: 3,
            ),
            TextInput(t('Job or project (optional)'), _project),
          ],
        ),
      ],
    ),
  );
}
