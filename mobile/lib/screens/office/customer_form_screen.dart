import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../widgets/form_bits.dart';

/// Adds a customer, or changes one, with every detail the web form has.
/// Pops the saved customer's id.
class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.id, this.supplier = false});

  /// The customer to change; null adds a new one.
  final int? id;

  /// Words for a supplier instead of a customer (they are the same record).
  final bool supplier;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _name = TextEditingController();
  final _company = TextEditingController();
  final _gstin = TextEditingController();
  final _pan = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _phone = TextEditingController();
  final _address1 = TextEditingController();
  final _address2 = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  final _creditLimit = TextEditingController();
  final _creditDays = TextEditingController(text: '30');
  final _notes = TextEditingController();
  String _type = 'individual';
  int? _stateId;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _company,
      _gstin,
      _pan,
      _email,
      _mobile,
      _phone,
      _address1,
      _address2,
      _city,
      _pincode,
      _creditLimit,
      _creditDays,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = await SessionScope.read(context).api
          .item('Client', {'id': widget.id});
      if (!mounted) return;
      String s(String k) => c[k] == null ? '' : '${c[k]}';
      setState(() {
        _type = s('type').isEmpty ? 'individual' : s('type');
        _name.text = s('name');
        _company.text = s('company');
        _gstin.text = s('gstin');
        _pan.text = s('pan');
        _email.text = s('email');
        _mobile.text = s('mobile');
        _phone.text = s('phone');
        _address1.text = s('address_line1');
        _address2.text = s('address_line2');
        _city.text = s('city');
        _pincode.text = s('pincode');
        _creditLimit.text = toNum(c['credit_limit']) > 0
            ? plainNumber(toNum(c['credit_limit']))
            : '';
        _creditDays.text = s('credit_days').isEmpty ? '30' : s('credit_days');
        _notes.text = s('notes');
        _stateId = int.tryParse(s('state_id'));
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

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = t('Enter the name (at least 2 letters).'));
      return;
    }
    final gstin = _gstin.text.trim().toUpperCase();
    if (gstin.isNotEmpty &&
        !RegExp(r'^[0-9]{2}[A-Z0-9]{13}$').hasMatch(gstin)) {
      setState(
        () => _error = t(
          'A GSTIN has 15 letters and numbers, like 33ABCDE1234F1Z5.',
        ),
      );
      return;
    }
    String? v(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final body = {
      if (_editing) 'id': widget.id,
      'type': _type,
      'name': name,
      'company': v(_company),
      'gstin': gstin.isEmpty ? null : gstin,
      'pan': _pan.text.trim().isEmpty ? null : _pan.text.trim().toUpperCase(),
      'email': v(_email),
      'mobile': v(_mobile),
      'phone': v(_phone),
      'address_line1': v(_address1),
      'address_line2': v(_address2),
      'city': v(_city),
      'state_id': _stateId,
      'pincode': v(_pincode),
      'credit_limit': _creditLimit.text.trim().isEmpty
          ? null
          : parseAmount(_creditLimit.text),
      'credit_days': int.tryParse(_creditDays.text.trim()) ?? 30,
      'notes': v(_notes),
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = await SessionScope.read(context).api
          .task('Client', _editing ? 'update' : 'create', body);
      notifyBillsChanged();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(_editing ? widget.id : int.tryParse('${data['client_id'] ?? ''}'));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final who = widget.supplier ? t('supplier') : t('customer');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? t('Change {who}', {'who': who})
              : t('New {who}', {'who': who}),
        ),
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
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'individual',
                          label: Text(t('Person')),
                          icon: const Icon(Icons.person_outline_rounded),
                        ),
                        ButtonSegment(
                          value: 'business',
                          label: Text(t('Business')),
                          icon: const Icon(Icons.storefront_outlined),
                        ),
                      ],
                      selected: {_type},
                      onSelectionChanged: (s) =>
                          setState(() => _type = s.first),
                    ),
                    TextInput(
                      t('Name'),
                      _name,
                      key: const Key('client-name'),
                      capitalization: TextCapitalization.words,
                    ),
                    if (_type == 'business')
                      TextInput(
                        t('Company name'),
                        _company,
                        capitalization: TextCapitalization.words,
                      ),
                    TextInput(
                      t('Mobile number'),
                      _mobile,
                      key: const Key('client-mobile'),
                      keyboard: TextInputType.phone,
                    ),
                    TextInput(
                      t('Email'),
                      _email,
                      keyboard: TextInputType.emailAddress,
                    ),
                  ],
                ),
                FormSection(
                  title: t('Tax details'),
                  children: [
                    TextInput(
                      t('GSTIN'),
                      _gstin,
                      key: const Key('client-gstin'),
                      capitalization: TextCapitalization.characters,
                      hint: '33ABCDE1234F1Z5',
                    ),
                    TextInput(
                      t('PAN'),
                      _pan,
                      capitalization: TextCapitalization.characters,
                    ),
                  ],
                ),
                FormSection(
                  title: t('Address'),
                  children: [
                    TextInput(t('Address line 1'), _address1),
                    TextInput(t('Address line 2'), _address2),
                    TextInput(
                      t('Town or city'),
                      _city,
                      capitalization: TextCapitalization.words,
                    ),
                    StateInput(
                      t('State'),
                      _stateId,
                      onChanged: (v) => setState(() => _stateId = v),
                    ),
                    TextInput(
                      t('PIN code'),
                      _pincode,
                      keyboard: TextInputType.number,
                    ),
                    TextInput(
                      t('Other phone'),
                      _phone,
                      keyboard: TextInputType.phone,
                    ),
                  ],
                ),
                FormSection(
                  title: t('Credit'),
                  children: [
                    TextInput(
                      t('Days to pay'),
                      _creditDays,
                      keyboard: TextInputType.number,
                    ),
                    TextInput(
                      t('Credit limit (optional)'),
                      _creditLimit,
                      keyboard: moneyKeyboard,
                      prefix: '₹ ',
                    ),
                    TextInput(t('Notes'), _notes, maxLines: 3),
                  ],
                ),
              ],
            ),
    );
  }
}

/// Opens the full customer form and returns the saved customer's id.
Future<int?> openCustomerForm(
  BuildContext context, {
  int? id,
  bool supplier = false,
}) => Navigator.of(context).push<int>(
  MaterialPageRoute(
    builder: (_) => CustomerFormScreen(id: id, supplier: supplier),
  ),
);
