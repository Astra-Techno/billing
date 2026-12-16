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

/// The people on the shop's payroll, as on the web Staff page. These are
/// payroll records, not app sign-ins.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _rows = [];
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
      final res = await SessionScope.read(context).api
          .list('StaffMember', {'limit': 500});
      if (mounted) setState(() => _rows = res.rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open([int? id]) async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => StaffFormScreen(id: id)));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final monthly = _rows.fold<double>(
      0,
      (s, r) => s + toNum(r['monthly_salary']),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Staff')),
        actions: [
          TextButton.icon(
            key: const Key('staff-payroll'),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PayrollScreen())),
            icon: const Icon(Icons.payments_outlined),
            label: Text(t('Salaries')),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('staff-add'),
        onPressed: () => _open(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(t('Add staff')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _error != null
            ? ListView(children: [ErrorRetry(_error!, onRetry: _load)])
            : _loading && _rows.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _rows.isEmpty
            ? ListView(
                children: [
                  EmptyNote(
                    t('No staff yet. Add the people you pay a salary to.'),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Figure(t('People'), '${_rows.length}'),
                          ),
                          Expanded(
                            child: Figure(t('Salaries a month'), inr(monthly)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final r in _rows)
                          ListTile(
                            key: Key('staff-${r['id']}'),
                            onTap: () => _open(int.tryParse('${r['id']}')),
                            leading: Avatar('${r['name'] ?? ''}'),
                            title: Text(
                              '${r['name'] ?? ''}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              [
                                '${r['role'] ?? ''}',
                                '${r['mobile'] ?? ''}',
                              ].where((s) => s.isNotEmpty).join(' · '),
                              style: const TextStyle(color: AppColors.muted),
                            ),
                            trailing: Text(
                              inr(r['monthly_salary']),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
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

/// Adds or changes one person on the payroll.
class StaffFormScreen extends StatefulWidget {
  const StaffFormScreen({super.key, this.id});

  final int? id;

  @override
  State<StaffFormScreen> createState() => _StaffFormState();
}

class _StaffFormState extends State<StaffFormScreen> {
  final _name = TextEditingController();
  final _role = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _salary = TextEditingController();
  final _notes = TextEditingController();
  String _joined = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _role, _mobile, _email, _salary, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await SessionScope.read(context).api
          .item('StaffMember', {'id': widget.id});
      _name.text = '${s['name'] ?? ''}';
      _role.text = '${s['role'] ?? ''}';
      _mobile.text = '${s['mobile'] ?? ''}';
      _email.text = '${s['email'] ?? ''}';
      _salary.text = plainNumber(toNum(s['monthly_salary']));
      _notes.text = '${s['notes'] ?? ''}';
      _joined = '${s['join_date'] ?? ''}'.split(' ').first;
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final salary = parseAmount(_salary.text);
    String? problem;
    if (_name.text.trim().length < 2) {
      problem = t('Enter the person\'s name.');
    } else if (salary <= 0) {
      problem = t('Enter the monthly salary.');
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
          .task('StaffMember', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.id,
            'name': _name.text.trim(),
            'role': _role.text.trim(),
            'mobile': _mobile.text.trim(),
            'email': _email.text.trim(),
            'monthly_salary': salary,
            if (_joined.isNotEmpty) 'join_date': _joined,
            'notes': _notes.text.trim(),
          });
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final ok = await confirm(
      context,
      title: t('Take {name} off the staff list?', {'name': _name.text.trim()}),
      body: t(
        'Their past salary records stay. They are left out of new '
        'salary months.',
      ),
      action: t('Take off'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final data = await runTask(context, 'StaffMember', 'delete', {
      'id': widget.id,
    }, done: t('Taken off the staff list'));
    if (data != null) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_editing ? t('Change staff') : t('Add staff')),
      actions: [
        if (_editing && !_loading)
          IconButton(
            key: const Key('staff-remove'),
            tooltip: t('Take off'),
            onPressed: _saving ? null : _remove,
            icon: const Icon(Icons.person_remove_outlined),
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
                  TextInput(
                    t('Name'),
                    _name,
                    key: const Key('staff-name'),
                    capitalization: TextCapitalization.words,
                  ),
                  TextInput(
                    t('Job (for example, Cashier)'),
                    _role,
                    key: const Key('staff-role'),
                  ),
                  TextInput(
                    t('Monthly salary'),
                    _salary,
                    key: const Key('staff-salary'),
                    keyboard: moneyKeyboard,
                    prefix: '₹ ',
                  ),
                  DateInput(
                    t('Joined on'),
                    _joined,
                    allowEmpty: true,
                    onChanged: (d) => setState(() => _joined = d),
                  ),
                ],
              ),
              FormSection(
                title: t('Contact'),
                children: [
                  TextInput(
                    t('Mobile'),
                    _mobile,
                    keyboard: TextInputType.phone,
                  ),
                  TextInput(
                    t('Email'),
                    _email,
                    keyboard: TextInputType.emailAddress,
                    capitalization: TextCapitalization.none,
                  ),
                  TextInput(t('Notes'), _notes, maxLines: 3),
                ],
              ),
            ],
          ),
  );
}

/// One month's salaries: work them out from the staff list, adjust days,
/// bonus and cuts, then record each one as paid.
class PayrollScreen extends StatefulWidget {
  const PayrollScreen({super.key});

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  final _days = TextEditingController(text: '26');
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _period => {
    'month': _month.month,
    'year': _month.year,
  };

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await SessionScope.read(context).api
          .list('Payroll', {..._period, 'limit': 500});
      if (!mounted || seq != _seq) return;
      setState(() => _rows = res.rows);
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    final days = int.tryParse(_days.text.trim()) ?? 0;
    if (days < 1 || days > 31) {
      showMessage(context, t('Working days must be 1 to 31.'), error: true);
      return;
    }
    setState(() => _busy = true);
    final data = await runTask(context, 'Payroll', 'generate', {
      ..._period,
      'working_days': days,
    });
    if (mounted) setState(() => _busy = false);
    if (data != null && mounted) await _load();
  }

  Future<void> _edit(Map<String, dynamic> run) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _RunSheet(run: run),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _payAll() async {
    final unpaid = _rows.where((r) => r['status'] == 'draft').toList();
    final total = unpaid.fold<double>(0, (s, r) => s + toNum(r['net_pay']));
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => PaidSheet(
        title: t('Record {n} salaries as paid', {'n': unpaid.length}),
        amount: total,
        task: 'payAll',
        data: _period,
      ),
    );
    if (saved == true && mounted) {
      showMessage(context, t('Salaries recorded as paid'));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<double>(0, (s, r) => s + toNum(r['net_pay']));
    final unpaid = _rows.where((r) => r['status'] == 'draft').toList();
    return Scaffold(
      appBar: AppBar(title: Text(t('Salaries'))),
      bottomNavigationBar: unpaid.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  key: const Key('payroll-pay-all'),
                  onPressed: _busy ? null : _payAll,
                  child: Text(
                    t('Record all {n} as paid', {'n': unpaid.length}),
                  ),
                ),
              ),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            MonthBar(
              month: _month,
              onChanged: (m) {
                setState(() => _month = m);
                _load();
              },
            ),
            if (_error != null)
              ErrorRetry(_error!, onRetry: _load)
            else if (_loading && _rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (_rows.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(child: Figure(t('Total'), inr(total))),
                        Expanded(
                          child: Figure(
                            t('Paid'),
                            '${_rows.length - unpaid.length} / ${_rows.length}',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_rows.isEmpty || unpaid.isNotEmpty)
                FormSection(
                  title: _rows.isEmpty
                      ? t('No salaries worked out for {month} yet.', {
                          'month': monthLabel(_month),
                        })
                      : t('Work out again'),
                  children: [
                    Text(
                      _rows.isEmpty
                          ? t(
                              'This makes a salary line for everyone on the '
                              'staff list, for full attendance. You can change '
                              'days, bonus and cuts after.',
                            )
                          : t(
                              'This resets the unpaid lines to full '
                              'attendance from the staff list.',
                            ),
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    TextInput(
                      t('Working days in the month'),
                      _days,
                      key: const Key('payroll-days'),
                      keyboard: TextInputType.number,
                    ),
                    OutlinedButton(
                      key: const Key('payroll-generate'),
                      onPressed: _busy ? null : _generate,
                      child: Text(t('Work out salaries')),
                    ),
                  ],
                ),
              if (_rows.isNotEmpty)
                Card(
                  child: Column(
                    children: [
                      for (final r in _rows)
                        ListTile(
                          key: Key('run-${r['id']}'),
                          onTap: () => _edit(r),
                          title: Text(
                            '${r['staff_name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            [
                              t('{d} of {w} days', {
                                'd': r['days_worked'] ?? 0,
                                'w': r['working_days'] ?? 0,
                              }),
                              if (toNum(r['bonus']) > 0)
                                t('bonus {amount}', {
                                  'amount': inr(r['bonus']),
                                }),
                              if (toNum(r['deductions']) > 0)
                                t('cut {amount}', {
                                  'amount': inr(r['deductions']),
                                }),
                            ].join(' · '),
                            style: const TextStyle(color: AppColors.muted),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                inr(r['net_pay']),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              DocStatus(
                                r['status'] == 'draft'
                                    ? 'unpaid'
                                    : '${r['status']}',
                              ),
                            ],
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

/// Days worked, bonus and cuts for one person's month, and paying it.
class _RunSheet extends StatefulWidget {
  const _RunSheet({required this.run});

  final Map<String, dynamic> run;

  @override
  State<_RunSheet> createState() => _RunSheetState();
}

class _RunSheetState extends State<_RunSheet> {
  late final _days = TextEditingController(
    text: '${widget.run['days_worked'] ?? ''}',
  );
  late final _bonus = TextEditingController(
    text: toNum(widget.run['bonus']) > 0
        ? plainNumber(toNum(widget.run['bonus']))
        : '',
  );
  late final _cuts = TextEditingController(
    text: toNum(widget.run['deductions']) > 0
        ? plainNumber(toNum(widget.run['deductions']))
        : '',
  );
  late final _note = TextEditingController(text: '${widget.run['note'] ?? ''}');
  bool _busy = false;
  String? _error;

  bool get _draft => widget.run['status'] == 'draft';

  @override
  void dispose() {
    for (final c in [_days, _bonus, _cuts, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _net {
    final basic = toNum(widget.run['basic_salary']);
    final working = toNum(widget.run['working_days']);
    final days = double.tryParse(_days.text.trim()) ?? 0;
    final pay = working > 0 ? basic * days / working : 0;
    return ((pay + parseAmount(_bonus.text) - parseAmount(_cuts.text)) * 100)
            .roundToDouble() /
        100;
  }

  bool _valid() {
    final days = int.tryParse(_days.text.trim());
    final working = toNum(widget.run['working_days']);
    if (days == null || days < 0 || days > working) {
      setState(
        () => _error = t('Days worked must be 0 to {w}.', {
          'w': plainNumber(working),
        }),
      );
      return false;
    }
    if (_net < 0) {
      setState(() => _error = t('The cut is more than the pay.'));
      return false;
    }
    return true;
  }

  Map<String, dynamic> get _changes => {
    'id': widget.run['id'],
    'days_worked': int.parse(_days.text.trim()),
    'bonus': parseAmount(_bonus.text),
    'deductions': parseAmount(_cuts.text),
    'note': _note.text.trim(),
  };

  Future<void> _save() async {
    if (!_valid()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('Payroll', 'update', _changes);
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay() async {
    if (!_valid()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = SessionScope.read(context).api;
    try {
      // Save any change first, so the paid amount is the one shown.
      await api.task('Payroll', 'update', _changes);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final nav = Navigator.of(context);
    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => PaidSheet(
        title: t('Record salary paid to {name}', {
          'name': widget.run['staff_name'] ?? '',
        }),
        amount: _net,
        task: 'pay',
        data: {'id': widget.run['id']},
      ),
    );
    if (paid == true) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${run['staff_name'] ?? ''}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              t('Salary {amount} a month', {
                'amount': inr(run['basic_salary']),
              }),
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            FormError(_error),
            if (!_draft) ...[
              InfoRow(t('Paid'), inr(run['net_pay']), bold: true),
              InfoRow(t('Paid on'), shortDate(run['paid_date'])),
              InfoRow(t('Paid by'), methodWords(run['method'])),
            ] else ...[
              TextInput(
                t('Days worked'),
                _days,
                key: const Key('run-days'),
                keyboard: TextInputType.number,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextInput(
                t('Bonus'),
                _bonus,
                key: const Key('run-bonus'),
                keyboard: moneyKeyboard,
                prefix: '₹ ',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextInput(
                t('Cuts (advance, leave)'),
                _cuts,
                key: const Key('run-cuts'),
                keyboard: moneyKeyboard,
                prefix: '₹ ',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextInput(t('Note'), _note),
              const SizedBox(height: 12),
              InfoRow(t('Pay'), inr(_net), bold: true),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('run-save'),
                      onPressed: _busy ? null : _save,
                      child: Text(t('Save')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('run-pay'),
                      onPressed: _busy ? null : _pay,
                      child: Text(t('Record as paid')),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Records that a salary (or all of a month's) was paid. It only notes the
/// payment, and adds it to expenses; no money is sent.
class PaidSheet extends StatefulWidget {
  const PaidSheet({
    super.key,
    required this.title,
    required this.amount,
    required this.task,
    required this.data,
  });

  final String title;
  final double amount;

  /// `pay` for one person, `payAll` for the month.
  final String task;
  final Map<String, dynamic> data;

  @override
  State<PaidSheet> createState() => _PaidSheetState();
}

class _PaidSheetState extends State<PaidSheet> {
  String _method = 'cash';
  String _date = today();
  final _reference = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('Payroll', widget.task, {
        ...widget.data,
        'method': _method,
        'paid_date': _date,
        'reference': _reference.text.trim(),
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
      20,
      0,
      20,
      20 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          t('{amount} is added to expenses under Salary.', {
            'amount': inr(widget.amount),
          }),
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        MethodPicker(
          value: _method,
          onChanged: (m) => setState(() => _method = m),
        ),
        const SizedBox(height: 12),
        DateInput(
          t('Paid on'),
          _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 12),
        TextInput(t('Reference (optional)'), _reference),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('paid-save'),
          onPressed: _busy ? null : _save,
          child: Text(t('Record as paid')),
        ),
      ],
    ),
  );
}
