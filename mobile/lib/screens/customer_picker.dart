import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';
import 'office/customer_form_screen.dart';

class CustomerPick {
  const CustomerPick(this.client);

  final Map<String, dynamic> client;
}

/// Search existing customers or add a new one by name and phone.
/// [supplier] words it for picking who the shop buys from (suppliers are
/// kept with customers) and adds a new one with the full form.
class CustomerPicker extends StatefulWidget {
  const CustomerPicker({super.key, this.supplier = false});

  final bool supplier;

  @override
  State<CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<CustomerPicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _search.text.trim();
      final res = await SessionScope.read(context).api.list('Client', {
        'limit': 50,
        'sort_by': 'c.name',
        'sort_order': 'asc',
        'filter.active': 1,
        if (q.isNotEmpty) 'filter.search': '%$q%',
      });
      if (mounted) setState(() => _rows = res.rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addNew() async {
    if (widget.supplier) {
      final api = SessionScope.read(context).api;
      final id = await openCustomerForm(context, supplier: true);
      if (id == null || !mounted) return;
      try {
        final c = await api.item('Client', {'id': id});
        if (mounted) Navigator.of(context).pop(CustomerPick({'id': id, ...c}));
      } on ApiException catch (e) {
        if (mounted) showMessage(context, e.message, error: true);
      }
      return;
    }
    final created = await showAddCustomer(
      context,
      initialName: _search.text.trim(),
    );
    if (created != null && mounted) {
      Navigator.of(context).pop(CustomerPick(created));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.supplier ? t('Choose supplier') : t('Choose customer'),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _load);
              },
              decoration: InputDecoration(
                hintText: t('Name or phone number'),
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          ListTile(
            onTap: _addNew,
            leading: const CircleAvatar(
              backgroundColor: AppColors.primary,
              child: Icon(Icons.person_add_alt_1_rounded, color: Colors.white),
            ),
            title: Text(
              widget.supplier ? t('Add new supplier') : t('Add new customer'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : _rows.isEmpty
                ? EmptyNote(
                    t('No customer found.'),
                    icon: Icons.people_alt_outlined,
                  )
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, i) {
                      final c = _rows[i];
                      final owes = toNum(c['outstanding_balance']);
                      return ListTile(
                        onTap: () => Navigator.of(context).pop(CustomerPick(c)),
                        leading: Avatar('${c['name']}'),
                        title: Text(
                          '${c['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${c['mobile'] ?? c['company'] ?? ''}'),
                        trailing: owes > 0
                            ? Text(
                                t('{amount} due', {'amount': inr(owes)}),
                                style: const TextStyle(
                                  color: AppColors.warn,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Small form to add a walk-in as a saved customer. Returns the new customer.
Future<Map<String, dynamic>?> showAddCustomer(
  BuildContext context, {
  String initialName = '',
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => _AddCustomerSheet(initialName: initialName),
  );
}

class _AddCustomerSheet extends StatefulWidget {
  const _AddCustomerSheet({required this.initialName});

  final String initialName;

  @override
  State<_AddCustomerSheet> createState() => _AddCustomerSheetState();
}

class _AddCustomerSheetState extends State<_AddCustomerSheet> {
  late final _name = TextEditingController(
    text: RegExp(r'^[0-9 +]+$').hasMatch(widget.initialName)
        ? ''
        : widget.initialName,
  );
  late final _mobile = TextEditingController(
    text: RegExp(r'^[0-9 +]+$').hasMatch(widget.initialName)
        ? widget.initialName
        : '',
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final mobile = _mobile.text.trim();
    if (name.isEmpty) {
      setState(() => _error = t('Enter the customer name.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final data = await SessionScope.read(context).api
          .task('Client', 'create', {
            'name': name,
            'mobile': mobile.isEmpty ? null : mobile,
            'type': 'individual',
          });
      nav.pop({'id': data['client_id'], 'name': name, 'mobile': mobile});
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('New customer'),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: t('Name')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _mobile,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
            ],
            decoration: InputDecoration(
              labelText: t('Mobile number (optional)'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(t('Save customer')),
          ),
        ],
      ),
    );
  }
}
