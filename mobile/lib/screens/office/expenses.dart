import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import 'money_bits.dart';

/// Shop expenses one month at a time, as on the web Expenses page.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final (from, to) = monthRange(_month);
    final q = _search.text.trim();
    try {
      final res = await SessionScope.read(context).api.list('Expense', {
        'limit': 500,
        'sort_by': 'e.expense_date',
        'sort_order': 'desc',
        'filter.from_date': from,
        'filter.to_date': to,
        if (q.isNotEmpty) 'filter.search': '%$q%',
      });
      if (!mounted || seq != _seq) return;
      setState(() => _rows = res.rows);
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _open([int? id]) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => ExpenseFormScreen(id: id)));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<double>(0, (s, r) => s + toNum(r['total_amount']));
    final gst = _rows.fold<double>(0, (s, r) => s + toNum(r['gst_amount']));
    return Scaffold(
      appBar: AppBar(title: Text(t('Expenses'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('expense-add'),
        onPressed: () => _open(),
        icon: const Icon(Icons.add_rounded),
        label: Text(t('Add expense')),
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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: Figure(t('Spent'), inr(total))),
                    Expanded(child: Figure(t('GST in it'), inr(gst))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), _load);
              },
              decoration: InputDecoration(
                hintText: t('What, who or category'),
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              ErrorRetry(_error!, onRetry: _load)
            else if (_loading && _rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_rows.isEmpty)
              EmptyNote(
                t('No expenses in {month}.', {'month': monthLabel(_month)}),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final r in _rows)
                      ListTile(
                        key: Key('expense-${r['id']}'),
                        onTap: () => _open(int.tryParse('${r['id']}')),
                        title: Text(
                          '${r['description'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            shortDate(r['expense_date']),
                            '${r['category_name'] ?? ''}',
                            '${r['vendor_name'] ?? ''}',
                            methodWords(r['method']),
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        trailing: Text(
                          inr(r['total_amount']),
                          style: const TextStyle(fontWeight: FontWeight.w700),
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

/// Adds or changes one expense.
class ExpenseFormScreen extends StatefulWidget {
  const ExpenseFormScreen({super.key, this.id});

  final int? id;

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseFormScreen> {
  final _desc = TextEditingController();
  final _total = TextEditingController();
  final _gst = TextEditingController();
  final _vendor = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  String _date = today();
  String _method = 'cash';
  int? _category;
  List<(int?, String)> _categories = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_desc, _total, _gst, _vendor, _reference, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final rows = await SessionScope.read(context).api.all('ExpenseCategory');
    _categories = [
      (null, t('No category')),
      for (final r in rows)
        if (int.tryParse('${r['id']}') != null)
          (int.parse('${r['id']}'), '${r['name'] ?? ''}'),
    ];
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    try {
      await _loadCategories();
      if (_editing) {
        final e = await api.item('Expense', {'id': widget.id});
        _desc.text = '${e['description'] ?? ''}';
        _total.text = plainNumber(toNum(e['total_amount']));
        _gst.text = toNum(e['gst_amount']) > 0
            ? plainNumber(toNum(e['gst_amount']))
            : '';
        _vendor.text = '${e['vendor_name'] ?? ''}';
        _reference.text = '${e['reference'] ?? ''}';
        _notes.text = '${e['notes'] ?? ''}';
        _date = '${e['expense_date'] ?? _date}'.split(' ').first;
        _method = '${e['method'] ?? 'cash'}';
        _category = int.tryParse('${e['category_id'] ?? ''}');
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addCategory() async {
    final text =
        (await showDialog<String>(
          context: context,
          builder: (_) => const _CategoryDialog(),
        ))?.trim() ??
        '';
    if (text.isEmpty || !mounted) return;
    final data = await runTask(context, 'Expense', 'addCategory', {
      'name': text,
    });
    if (data == null || !mounted) return;
    final id = int.tryParse('${data['category_id'] ?? ''}');
    try {
      await _loadCategories();
    } on ApiException catch (_) {
      _categories = [..._categories, if (id != null) (id, text)];
    }
    if (mounted) setState(() => _category = id);
  }

  Future<void> _save() async {
    final total = parseAmount(_total.text);
    final gst = parseAmount(_gst.text);
    String? problem;
    if (_desc.text.trim().isEmpty) {
      problem = t('Say what the money was spent on.');
    } else if (total <= 0) {
      problem = t('Enter the amount spent.');
    } else if (gst < 0 || gst >= total) {
      problem = t('The GST must be less than the amount spent.');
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
          .task('Expense', _editing ? 'update' : 'create', {
            if (_editing) 'id': widget.id,
            'description': _desc.text.trim(),
            'total_amount': total,
            'gst_amount': gst,
            'expense_date': _date,
            'category_id': ?_category,
            'vendor_name': _vendor.text.trim(),
            'method': _method,
            'reference': _reference.text.trim(),
            'notes': _notes.text.trim(),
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
      title: t('Delete this expense?'),
      body: t('It is removed from your records. This cannot be undone.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    final data = await runTask(context, 'Expense', 'delete', {
      'id': widget.id,
    }, done: t('Expense deleted'));
    if (data != null) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_editing ? t('Change expense') : t('Add expense')),
      actions: [
        if (_editing && !_loading)
          IconButton(
            key: const Key('expense-delete'),
            tooltip: t('Delete'),
            onPressed: _saving ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    ),
    bottomNavigationBar: _loading
        ? null
        : SaveBar(label: t('Save expense'), busy: _saving, onPressed: _save),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              FormError(_error),
              FormSection(
                children: [
                  TextInput(
                    t('What was it for?'),
                    _desc,
                    key: const Key('expense-desc'),
                  ),
                  TextInput(
                    t('Amount spent'),
                    _total,
                    key: const Key('expense-total'),
                    keyboard: moneyKeyboard,
                    prefix: '₹ ',
                  ),
                  TextInput(
                    t('GST in that amount (if any)'),
                    _gst,
                    key: const Key('expense-gst'),
                    keyboard: moneyKeyboard,
                    prefix: '₹ ',
                  ),
                  DateInput(
                    t('Date'),
                    _date,
                    onChanged: (d) => setState(() => _date = d),
                  ),
                ],
              ),
              FormSection(
                title: t('Category'),
                children: [
                  ChoiceInput<int?>(
                    t('Category'),
                    _category,
                    _categories,
                    onChanged: (v) => setState(() => _category = v),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('category-add'),
                      onPressed: _addCategory,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(t('New category')),
                    ),
                  ),
                ],
              ),
              FormSection(
                title: t('Paid by'),
                children: [
                  MethodPicker(
                    value: _method,
                    onChanged: (m) => setState(() => _method = m),
                  ),
                  TextInput(t('Paid to (shop or person)'), _vendor),
                  TextInput(t('Reference or bill number'), _reference),
                  TextInput(t('Notes'), _notes, maxLines: 3),
                ],
              ),
            ],
          ),
  );
}

/// Asks for a new category's name. It owns its text box, so the box lives
/// as long as the dialog does, closing animation included.
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog();

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('New category')),
      content: TextField(
        key: const Key('category-name'),
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: t('For example, Rent')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('Cancel')),
        ),
        FilledButton(
          key: const Key('category-save'),
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(t('Add')),
        ),
      ],
    );
  }
}
