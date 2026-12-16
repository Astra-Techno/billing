import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/reference.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../account.dart';
import 'counters.dart';
import 'team.dart';

/// True for the shop's owner and admins, who may change its settings.
bool isManager(BuildContext context) {
  final role = SessionScope.read(context).business?.role;
  return role == 'owner' || role == 'admin';
}

/// The shop's settings, as the web Settings page has them.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = isManager(context);
    Widget link(
      String key,
      IconData icon,
      String title,
      String subtitle,
      Widget Function() open,
    ) => ListTile(
      key: Key(key),
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => open())),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('Settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (!manager)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                t(
                  'Only the shop\'s owner and admins can change shop settings.',
                ),
                style: const TextStyle(color: AppColors.muted),
              ),
            )
          else ...[
            Card(
              child: Column(
                children: [
                  link(
                    'settings-profile',
                    Icons.storefront_outlined,
                    t('Shop details'),
                    t('Name, contact and address on bills'),
                    () => const ShopDetailsScreen(ShopPart.profile),
                  ),
                  link(
                    'settings-gst',
                    Icons.receipt_long_outlined,
                    t('GST details'),
                    t('GSTIN, PAN and CIN'),
                    () => const ShopDetailsScreen(ShopPart.gst),
                  ),
                  link(
                    'settings-payment',
                    Icons.account_balance_outlined,
                    t('Payment details'),
                    t('UPI ID and bank account printed on bills'),
                    () => const ShopDetailsScreen(ShopPart.payment),
                  ),
                  link(
                    'settings-bills',
                    Icons.description_outlined,
                    t('Bill settings'),
                    t('Notes, terms and bill numbers'),
                    () => const ShopDetailsScreen(ShopPart.bills),
                  ),
                  link(
                    'settings-features',
                    Icons.toggle_on_outlined,
                    t('Features'),
                    t('Turn parts of the app on or off'),
                    () => const FeaturesScreen(),
                  ),
                  link(
                    'settings-tax',
                    Icons.percent_rounded,
                    t('Tax rates'),
                    t('GST rates to pick on items and bills'),
                    () => const TaxRatesScreen(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  link(
                    'settings-team',
                    Icons.group_outlined,
                    t('Team'),
                    t('Who can sign in, and what they can do'),
                    () => const TeamScreen(),
                  ),
                  link(
                    'settings-counters',
                    Icons.point_of_sale_outlined,
                    t('Billing counters'),
                    t('Counters, their PCs and cashier shifts'),
                    () => const CountersScreen(),
                  ),
                  link(
                    'settings-add-shop',
                    Icons.add_business_outlined,
                    t('Add a shop'),
                    t('Open another shop under your account'),
                    () => const AddShopScreen(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Card(
            child: Column(
              children: [
                link(
                  'settings-me',
                  Icons.person_outline_rounded,
                  t('My details'),
                  t('Your name and mobile'),
                  () => const ProfileScreen(),
                ),
                link(
                  'settings-password',
                  Icons.lock_outline_rounded,
                  t('Change password'),
                  t('The password you sign in with'),
                  () => const PasswordScreen(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Which part of the shop's details a [ShopDetailsScreen] changes. Each
/// part saves with its own server task, as the web tabs do.
enum ShopPart { profile, gst, payment, bills }

class ShopDetailsScreen extends StatefulWidget {
  const ShopDetailsScreen(this.part, {super.key});

  final ShopPart part;

  @override
  State<ShopDetailsScreen> createState() => _ShopDetailsState();
}

class _ShopDetailsState extends State<ShopDetailsScreen> {
  static const _fields = [
    'name',
    'mobile',
    'email',
    'website',
    'address_line1',
    'address_line2',
    'city',
    'pincode',
    'gstin',
    'pan',
    'cin',
    'upi_id',
    'bank_account_name',
    'bank_name',
    'bank_account_no',
    'bank_ifsc',
    'invoice_notes',
    'invoice_terms',
  ];
  final _c = {for (final f in _fields) f: TextEditingController()};
  String _type = 'proprietorship';
  int? _state;
  bool _draftNumbers = false;
  Map<String, dynamic> _series = {};
  final _seriesPrefix = <String, TextEditingController>{};
  final _seriesNext = <String, TextEditingController>{};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  /// Document types the server's number series take, with their defaults.
  static const seriesTypes = [
    ('invoice', 'INV'),
    ('quote', 'QTE'),
    ('credit_note', 'CN'),
    ('po', 'PO'),
    ('dc', 'DC'),
    ('pi', 'PI'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      ..._c.values,
      ..._seriesPrefix.values,
      ..._seriesNext.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    try {
      final b = await api.item('Business');
      for (final f in _fields) {
        _c[f]!.text = '${b[f] ?? ''}';
      }
      _type = '${b['business_type'] ?? 'proprietorship'}';
      _state = int.tryParse('${b['state_id'] ?? ''}');
      _draftNumbers = '${b['draft_invoice_number_enabled'] ?? 0}' == '1';
      if (widget.part == ShopPart.bills) {
        try {
          _series = await api.task('Sequence', 'list');
        } on ApiException catch (_) {}
        for (final (type, prefix) in seriesTypes) {
          final s = _series[type];
          _seriesPrefix[type] = TextEditingController(
            text: s is Map ? '${s['prefix']}' : prefix,
          );
          _seriesNext[type] = TextEditingController(
            text: s is Map ? '${s['next_number']}' : '',
          );
        }
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  String _v(String f) => _c[f]!.text.trim();

  String get _title => switch (widget.part) {
    ShopPart.profile => t('Shop details'),
    ShopPart.gst => t('GST details'),
    ShopPart.payment => t('Payment details'),
    ShopPart.bills => t('Bill settings'),
  };

  String? _problem() {
    switch (widget.part) {
      case ShopPart.profile:
        if (_v('name').length < 2) return t('Enter the shop\'s name.');
        if (_v('mobile').isEmpty) return t('Enter the shop\'s mobile number.');
        if (_state == null) {
          return t('Choose the shop\'s state. GST on bills depends on it.');
        }
      case ShopPart.gst:
        if (!RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$')
            .hasMatch(_v('gstin').toUpperCase())) {
          return t(
            'Check the GSTIN. It has 15 letters and numbers, like '
            '29AABCU9603R1Z6.',
          );
        }
      case ShopPart.payment:
        final ifsc = _v('bank_ifsc').toUpperCase();
        if (ifsc.isNotEmpty &&
            !RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
          return t('Check the IFSC code. It looks like SBIN0001234.');
        }
      case ShopPart.bills:
        for (final (type, _) in seriesTypes) {
          final next = _seriesNext[type]!.text.trim();
          if (_seriesPrefix[type]!.text.trim().isEmpty) {
            return t('Each bill number needs a start, like INV.');
          }
          if (next.isNotEmpty && (int.tryParse(next) ?? 0) < 1) {
            return t('The next number must be 1 or more.');
          }
        }
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final session = SessionScope.read(context);
    final api = session.api;
    final nav = Navigator.of(context);
    try {
      switch (widget.part) {
        case ShopPart.profile:
          await api.task('Business', 'updateProfile', {
            'name': _v('name'),
            'business_type': _type,
            'mobile': _v('mobile'),
            'email': _v('email'),
            'website': _v('website'),
            'address_line1': _v('address_line1'),
            'address_line2': _v('address_line2'),
            'city': _v('city'),
            'state_id': _state,
            'pincode': _v('pincode'),
          });
          await session.renameShop(_v('name'));
        case ShopPart.gst:
          await api.task('Business', 'updateGst', {
            'gstin': _v('gstin').toUpperCase(),
            'pan': _v('pan').toUpperCase(),
            'cin': _v('cin').toUpperCase(),
          });
        case ShopPart.payment:
          await api.task('Business', 'updateBank', {
            'upi_id': _v('upi_id'),
            'bank_account_name': _v('bank_account_name'),
            'bank_name': _v('bank_name'),
            'bank_account_no': _v('bank_account_no'),
            'bank_ifsc': _v('bank_ifsc').toUpperCase(),
          });
        case ShopPart.bills:
          await api.task('Business', 'updateProfile', {
            'name': _v('name'),
            'mobile': _v('mobile'),
            'draft_invoice_number_enabled': _draftNumbers,
            'invoice_notes': _v('invoice_notes'),
            'invoice_terms': _v('invoice_terms'),
          });
          for (final (type, _) in seriesTypes) {
            final old = _series[type];
            final prefix = _seriesPrefix[type]!.text.trim().toUpperCase();
            // Sends the next number only when it was changed here, so a
            // bill made meanwhile on another device is never numbered twice.
            final typed = int.tryParse(_seriesNext[type]!.text.trim());
            final next = old is Map && '${old['next_number']}' == '$typed'
                ? null
                : typed;
            if (old is Map && '${old['prefix']}' == prefix && next == null) {
              continue;
            }
            await api.task('Sequence', 'update', {
              'type': type,
              'prefix': prefix,
              'padding': old is Map ? old['padding'] ?? 4 : 4,
              'next_number': ?next,
            });
          }
      }
      if (mounted) showMessage(context, t('Saved'));
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  TextInput _input(
    String label,
    String field, {
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.sentences,
    int lines = 1,
    String? hint,
  }) => TextInput(
    label,
    _c[field]!,
    key: Key('shop-$field'),
    keyboard: keyboard,
    capitalization: caps,
    maxLines: lines,
    hint: hint,
  );

  List<Widget> _form() {
    const upper = TextCapitalization.characters;
    const none = TextCapitalization.none;
    switch (widget.part) {
      case ShopPart.profile:
        return [
          FormSection(
            children: [
              _input(t('Shop name'), 'name', caps: TextCapitalization.words),
              ChoiceInput<String>(
                t('Type of business'),
                _type,
                businessTypes(),
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              _input(t('Mobile'), 'mobile', keyboard: TextInputType.phone),
              _input(
                t('Email'),
                'email',
                keyboard: TextInputType.emailAddress,
                caps: none,
              ),
              _input(
                t('Website'),
                'website',
                keyboard: TextInputType.url,
                caps: none,
              ),
            ],
          ),
          FormSection(
            title: t('Address on bills'),
            children: [
              _input(t('Address line 1'), 'address_line1'),
              _input(t('Address line 2'), 'address_line2'),
              _input(t('City'), 'city', caps: TextCapitalization.words),
              StateInput(
                t('State'),
                _state,
                onChanged: (v) => setState(() => _state = v),
              ),
              _input(t('PIN code'), 'pincode', keyboard: TextInputType.number),
            ],
          ),
        ];
      case ShopPart.gst:
        return [
          FormSection(
            children: [
              _input(t('GSTIN'), 'gstin', caps: upper),
              _input(t('PAN'), 'pan', caps: upper),
              _input(t('CIN (companies only)'), 'cin', caps: upper),
            ],
          ),
        ];
      case ShopPart.payment:
        return [
          FormSection(
            title: t('UPI'),
            children: [
              _input(t('UPI ID'), 'upi_id', caps: none, hint: 'shop@upi'),
              Text(
                t('Bills show a QR code for this UPI ID.'),
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
          FormSection(
            title: t('Bank account'),
            children: [
              _input(
                t('Name on the account'),
                'bank_account_name',
                caps: TextCapitalization.words,
              ),
              _input(t('Bank'), 'bank_name', caps: TextCapitalization.words),
              _input(
                t('Account number'),
                'bank_account_no',
                keyboard: TextInputType.number,
              ),
              _input(t('IFSC code'), 'bank_ifsc', caps: upper),
            ],
          ),
        ];
      case ShopPart.bills:
        return [
          FormSection(
            title: t('Printed on every bill'),
            children: [
              _input(t('Note'), 'invoice_notes', lines: 3),
              _input(t('Terms'), 'invoice_terms', lines: 4),
            ],
          ),
          FormSection(
            title: t('Bill numbers'),
            children: [
              SwitchInput(
                t('Number drafts too'),
                _draftNumbers,
                key: const Key('shop-draft-numbers'),
                subtitle: t(
                  'Give a bill its number as soon as it is saved, not when '
                  'it is sent.',
                ),
                onChanged: (v) => setState(() => _draftNumbers = v),
              ),
              const SizedBox(height: 8),
              for (final (type, _) in seriesTypes) _seriesRow(type),
              Text(
                t(
                  'Leave the next number empty to keep counting from where '
                  'it is. Numbers start again each financial year.',
                ),
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ];
    }
  }

  Widget _seriesRow(String type) {
    final label = switch (type) {
      'invoice' => t('Bills'),
      'quote' => t('Quotes'),
      'credit_note' => t('Credit notes'),
      'po' => t('Purchase orders'),
      'dc' => t('Delivery challans'),
      _ => t('Purchase bills'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextInput(
                t('Starts with'),
                _seriesPrefix[type]!,
                key: Key('series-$type-prefix'),
                capitalization: TextCapitalization.characters,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextInput(
                t('Next number'),
                _seriesNext[type]!,
                key: Key('series-$type-next'),
                keyboard: TextInputType.number,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title)),
    bottomNavigationBar: _loading
        ? null
        : SaveBar(label: t('Save'), busy: _saving, onPressed: _save),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [FormError(_error), ..._form()],
          ),
  );
}

/// The web app's optional features, as on its Features tab. The core
/// pages (bills, customers, items) are always on.
List<(String, String, String)> featureList() => [
  ('quotes', t('Quotes'), t('Price quotes before the bill')),
  ('expenses', t('Expenses'), t('Record what the shop spends')),
  ('purchases', t('Purchase bills'), t('Supplier bills, stock in, payments')),
  ('purchase_orders', t('Purchase orders'), t('Orders sent to suppliers')),
  (
    'delivery_challans',
    t('Delivery challans'),
    t('Goods sent before the bill'),
  ),
  ('credit_notes', t('Credit notes'), t('Returns and money taken off bills')),
  ('timesheets', t('Timesheets'), t('Hours worked by staff')),
  ('gst_returns', t('GST returns'), t('The GSTR-1 file for the GST portal')),
  ('reports', t('Reports'), t('Sales, expenses and unpaid bills')),
  ('payroll', t('Salaries'), t('Staff list and monthly salaries')),
];

/// What the web app turns on when nothing is saved yet.
const defaultFeatures = {
  'quotes': true,
  'expenses': true,
  'purchases': false,
  'purchase_orders': false,
  'delivery_challans': false,
  'credit_notes': false,
  'timesheets': false,
  'gst_returns': true,
  'reports': true,
  'payroll': false,
};

class FeaturesScreen extends StatefulWidget {
  const FeaturesScreen({super.key});

  @override
  State<FeaturesScreen> createState() => _FeaturesScreenState();
}

class _FeaturesScreenState extends State<FeaturesScreen> {
  final _on = Map<String, bool>.of(defaultFeatures);
  Map<String, dynamic> _saved = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await SessionScope.read(context).api.task('Settings', 'get');
      final raw = s['features'];
      final parsed = raw is String ? jsonDecode(raw) : raw;
      if (parsed is Map<String, dynamic>) {
        _saved = parsed;
        for (final e in parsed.entries) {
          if (e.value is bool) _on[e.key] = e.value as bool;
        }
      }
    } on ApiException catch (e) {
      _error = e.message;
    } on FormatException catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('Settings', 'save', {
        // Keeps any switch this screen doesn't know about.
        'settings': {
          'features': jsonEncode({..._saved, ..._on}),
        },
      });
      if (mounted) showMessage(context, t('Saved'));
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Features'))),
    bottomNavigationBar: _loading
        ? null
        : SaveBar(label: t('Save'), busy: _saving, onPressed: _save),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              FormError(_error),
              Text(
                t(
                  'These switch pages on or off in the web app\'s menu. '
                  'Nothing already saved is deleted.',
                ),
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    for (final (key, title, about) in featureList())
                      SwitchListTile(
                        key: Key('feature-$key'),
                        title: Text(title),
                        subtitle: Text(about),
                        value: _on[key] ?? false,
                        onChanged: (v) => setState(() => _on[key] = v),
                      ),
                  ],
                ),
              ),
            ],
          ),
  );
}

/// The shop's GST rates.
class TaxRatesScreen extends StatefulWidget {
  const TaxRatesScreen({super.key});

  @override
  State<TaxRatesScreen> createState() => _TaxRatesScreenState();
}

class _TaxRatesScreenState extends State<TaxRatesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Bills and items pick from the shop's rates, so they read them again.
    Reference.clear('tax:');
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await SessionScope.read(context).api.list('TaxRate', {
        'limit': 100,
        'sort_by': 't.rate',
        'sort_order': 'asc',
      });
      if (mounted) setState(() => _rows = r.rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? rate]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TaxSheet(rate: rate),
    );
    if (saved == true) _load();
  }

  Future<void> _makeDefault(Map<String, dynamic> r) async {
    final data = await runTask(context, 'TaxRate', 'setDefault', {
      'id': r['id'],
    }, done: t('{name} is now the usual rate', {'name': '${r['name']}'}));
    if (data != null) _load();
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final ok = await confirm(
      context,
      title: t('Delete {name}?', {'name': '${r['name']}'}),
      body: t('Items and bills that already use it keep their GST.'),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final data = await runTask(context, 'TaxRate', 'delete', {
      'id': r['id'],
    }, done: t('Deleted'));
    if (data != null) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Tax rates'))),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('tax-add'),
      onPressed: () => _edit(),
      icon: const Icon(Icons.add),
      label: Text(t('Add rate')),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? ErrorRetry(_error!, onRetry: _load)
        : _rows.isEmpty
        ? EmptyNote(t('No tax rates yet.'))
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              Card(
                child: Column(
                  children: [
                    for (final r in _rows)
                      ListTile(
                        key: Key('tax-${r['id']}'),
                        title: Text('${r['name']}'),
                        subtitle: Text(
                          t('{rate}% (CGST {c}% + SGST {s}%, or IGST {i}%)', {
                            'rate': plainNumber(toNum(r['rate'])),
                            'c': plainNumber(toNum(r['cgst_rate'])),
                            's': plainNumber(toNum(r['sgst_rate'])),
                            'i': plainNumber(toNum(r['igst_rate'])),
                          }),
                        ),
                        leading: '${r['is_default']}' == '1'
                            ? const Icon(
                                Icons.star_rounded,
                                color: AppColors.warn,
                              )
                            : const Icon(Icons.percent_rounded),
                        onTap: () => _edit(r),
                        trailing: PopupMenuButton<String>(
                          key: Key('tax-menu-${r['id']}'),
                          onSelected: (v) =>
                              v == 'default' ? _makeDefault(r) : _delete(r),
                          itemBuilder: (_) => [
                            if ('${r['is_default']}' != '1')
                              PopupMenuItem(
                                value: 'default',
                                child: Text(t('Make it the usual rate')),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(t('Delete')),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
  );
}

class _TaxSheet extends StatefulWidget {
  const _TaxSheet({this.rate});

  final Map<String, dynamic>? rate;

  @override
  State<_TaxSheet> createState() => _TaxSheetState();
}

class _TaxSheetState extends State<_TaxSheet> {
  late final _name = TextEditingController(
    text: '${widget.rate?['name'] ?? ''}',
  );
  late final _rate = TextEditingController(
    text: widget.rate == null ? '' : plainNumber(toNum(widget.rate!['rate'])),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final rate = double.tryParse(_rate.text.trim());
    if (_name.text.trim().isEmpty || rate == null || rate < 0 || rate > 100) {
      setState(() => _error = t('Enter a name and a rate from 0 to 100.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final id = widget.rate?['id'];
      await SessionScope.read(context).api.task(
        'TaxRate',
        id == null ? 'create' : 'update',
        {'id': ?id, 'name': _name.text.trim(), 'rate': rate},
      );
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
          widget.rate == null ? t('Add tax rate') : t('Change tax rate'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        TextInput(
          t('Name'),
          _name,
          key: const Key('tax-name'),
          hint: t('For example, GST 18%'),
        ),
        TextInput(
          t('Rate (%)'),
          _rate,
          key: const Key('tax-rate'),
          keyboard: moneyKeyboard,
        ),
        Text(
          t('It is split half CGST and half SGST, or all IGST out of state.'),
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('tax-save'),
          onPressed: _busy ? null : _save,
          child: Text(t('Save')),
        ),
      ],
    ),
  );
}
