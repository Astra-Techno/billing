import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/strings.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/form_bits.dart';

/// Kinds of business, as the web sign-up and settings list them.
List<(String, String)> businessTypes() => [
  ('proprietorship', t('Proprietorship or individual')),
  ('partnership', t('Partnership firm')),
  ('llp', t('LLP')),
  ('private_ltd', t('Private limited')),
  ('public_ltd', t('Public limited')),
  ('trust', t('Trust or NGO')),
  ('society', t('Society')),
  ('other', t('Other')),
];

/// A password box with a show/hide eye.
class PasswordInput extends StatefulWidget {
  const PasswordInput(this.label, this.controller, {super.key, this.hint});

  final String label;
  final TextEditingController controller;
  final String? hint;

  @override
  State<PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<PasswordInput> {
  bool _hide = true;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: widget.controller,
      obscureText: _hide,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        suffixIcon: IconButton(
          tooltip: _hide ? t('Show password') : t('Hide password'),
          onPressed: () => setState(() => _hide = !_hide),
          icon: Icon(
            _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
        ),
      ),
    ),
  );
}

/// The shop's own details, shared by sign-up and "add another shop".
class _ShopFields {
  final name = TextEditingController();
  final mobile = TextEditingController();
  final gstin = TextEditingController();
  final prefix = TextEditingController(text: 'INV');
  String type = 'proprietorship';
  int? stateId;

  void dispose() {
    name.dispose();
    mobile.dispose();
    gstin.dispose();
    prefix.dispose();
  }

  /// What is missing, or null when the shop can be created.
  String? problem() {
    if (name.text.trim().length < 2) return t('Enter the shop\'s name.');
    if (stateId == null) {
      return t('Choose the shop\'s state. GST on bills depends on it.');
    }
    final g = gstin.text.trim();
    if (g.isNotEmpty && g.length != 15) {
      return t('A GSTIN has 15 letters and numbers.');
    }
    return null;
  }

  List<Widget> widgets(
    void Function(VoidCallback) setState, {
    bool withMobile = true,
  }) => [
    TextInput(
      t('Shop name'),
      name,
      key: const Key('shop-name'),
      capitalization: TextCapitalization.words,
    ),
    ChoiceInput<String>(
      t('Type of business'),
      type,
      businessTypes(),
      onChanged: (v) => setState(() => type = v ?? type),
    ),
    if (withMobile)
      TextInput(
        t('Shop mobile'),
        mobile,
        key: const Key('shop-mobile'),
        keyboard: TextInputType.phone,
      ),
    StateInput(
      t('State'),
      stateId,
      key: const Key('shop-state'),
      onChanged: (v) => setState(() => stateId = v),
    ),
    TextInput(
      t('GSTIN (if registered)'),
      gstin,
      key: const Key('shop-gstin'),
      capitalization: TextCapitalization.characters,
    ),
    TextInput(
      t('Bill number starts with'),
      prefix,
      key: const Key('shop-prefix'),
      capitalization: TextCapitalization.characters,
    ),
  ];

  Map<String, dynamic> values() => {
    'business_type': type,
    'state_id': stateId,
    'gstin': gstin.text.trim().toUpperCase(),
    'invoice_prefix': prefix.text.trim().isEmpty
        ? 'INV'
        : prefix.text.trim().toUpperCase(),
  };
}

/// Makes a new account and its first shop, as the web sign-up page does.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.url});

  /// The server chosen on the sign-in screen.
  final String url;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  final _shop = _ShopFields();
  int _step = 1;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _mobile, _password, _again]) {
      c.dispose();
    }
    _shop.dispose();
    super.dispose();
  }

  void _next() {
    String? problem;
    if (_name.text.trim().length < 2) {
      problem = t('Enter your name.');
    } else if (!_email.text.contains('@')) {
      problem = t('Enter your email.');
    } else if (_mobile.text.trim().isEmpty) {
      problem = t('Enter your mobile number.');
    } else if (_password.text.length < 8) {
      problem = t('The password needs at least 8 characters.');
    } else if (_password.text != _again.text) {
      problem = t('The two passwords are not the same.');
    }
    setState(() {
      _error = problem;
      if (problem == null) _step = 2;
    });
  }

  Future<void> _submit() async {
    final problem = _shop.problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).register(
        url: widget.url,
        fields: {
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'mobile': _mobile.text.trim(),
          'password': _password.text,
          'password_confirmation': _again.text,
          'business_name': _shop.name.text.trim(),
          ..._shop.values(),
        },
      );
      nav.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t('Create an account')),
      leading: _step == 2
          ? IconButton(
              tooltip: t('Back'),
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() {
                _step = 1;
                _error = null;
              }),
            )
          : null,
    ),
    bottomNavigationBar: SaveBar(
      label: _step == 1 ? t('Next') : t('Create my shop'),
      busy: _busy,
      onPressed: _step == 1 ? _next : _submit,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text(
          _step == 1
              ? t('Step 1 of 2: about you')
              : t('Step 2 of 2: about your shop'),
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        if (_step == 1)
          FormSection(
            children: [
              TextInput(
                t('Your name'),
                _name,
                key: const Key('reg-name'),
                capitalization: TextCapitalization.words,
              ),
              TextInput(
                t('Email'),
                _email,
                key: const Key('reg-email'),
                keyboard: TextInputType.emailAddress,
                capitalization: TextCapitalization.none,
              ),
              TextInput(
                t('Mobile'),
                _mobile,
                key: const Key('reg-mobile'),
                keyboard: TextInputType.phone,
              ),
              PasswordInput(
                t('Password'),
                _password,
                key: const Key('reg-password'),
                hint: t('At least 8 characters'),
              ),
              PasswordInput(
                t('Password again'),
                _again,
                key: const Key('reg-again'),
              ),
            ],
          )
        else
          FormSection(children: _shop.widgets(setState, withMobile: false)),
      ],
    ),
  );
}

/// Opens another shop under the signed-in account.
class AddShopScreen extends StatefulWidget {
  const AddShopScreen({super.key});

  @override
  State<AddShopScreen> createState() => _AddShopScreenState();
}

class _AddShopScreenState extends State<AddShopScreen> {
  final _shop = _ShopFields();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _shop.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    var problem = _shop.problem();
    if (problem == null && _shop.mobile.text.trim().isEmpty) {
      problem = t('Enter the shop\'s mobile number.');
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).addShop({
        'name': _shop.name.text.trim(),
        'mobile': _shop.mobile.text.trim(),
        ..._shop.values(),
      });
      nav.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Add a shop'))),
    bottomNavigationBar: SaveBar(
      label: t('Create the shop'),
      busy: _busy,
      onPressed: _submit,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text(
          t(
            'The new shop has its own bills, items and staff. You are its '
            'owner, and you can switch between shops from More.',
          ),
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        FormError(_error),
        FormSection(children: _shop.widgets(setState)),
      ],
    ),
  );
}

/// Pulls the invite code out of a pasted link, or takes the code itself.
String? inviteToken(String text) {
  final m = RegExp(r'[a-fA-F0-9]{20,}').allMatches(text.trim());
  return m.isEmpty ? null : m.last.group(0)!.toLowerCase();
}

/// Joins a shop from an invite link that its owner shared.
class JoinInviteScreen extends StatefulWidget {
  const JoinInviteScreen({super.key, required this.url});

  final String url;

  @override
  State<JoinInviteScreen> createState() => _JoinInviteScreenState();
}

class _JoinInviteScreenState extends State<JoinInviteScreen> {
  final _link = TextEditingController();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  String? _token;
  Map<String, dynamic>? _invite;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_link, _name, _mobile, _password, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasAccount => _invite?['user_exists'] == true;

  Future<void> _check() async {
    final token = inviteToken(_link.text);
    if (token == null) {
      setState(() => _error = t('Paste the whole invite link you were sent.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final invite = await SessionScope.read(context)
          .checkInvite(url: widget.url, token: token);
      if (mounted) {
        setState(() {
          _token = token;
          _invite = invite;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    String? problem;
    if (_hasAccount) {
      if (_password.text.isEmpty) problem = t('Enter your password.');
    } else if (_name.text.trim().length < 2) {
      problem = t('Enter your name.');
    } else if (_password.text.length < 8) {
      problem = t('The password needs at least 8 characters.');
    } else if (_password.text != _again.text) {
      problem = t('The two passwords are not the same.');
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).acceptInvite(
        url: widget.url,
        token: _token!,
        fields: _hasAccount
            ? {'password': _password.text}
            : {
                'name': _name.text.trim(),
                'mobile': _mobile.text.trim(),
                'password': _password.text,
                'password_confirmation': _again.text,
              },
      );
      nav.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = _invite;
    return Scaffold(
      appBar: AppBar(title: Text(t('Join a shop'))),
      bottomNavigationBar: SaveBar(
        label: invite == null ? t('Check the invite') : t('Join the shop'),
        busy: _busy,
        onPressed: invite == null ? _check : _join,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          FormError(_error),
          if (invite == null)
            FormSection(
              children: [
                Text(
                  t(
                    'Paste the invite link the shop owner sent you. It is '
                    'good for 7 days.',
                  ),
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                TextInput(
                  t('Invite link'),
                  _link,
                  key: const Key('invite-link'),
                  capitalization: TextCapitalization.none,
                  maxLines: 3,
                ),
              ],
            )
          else ...[
            Card(
              child: ListTile(
                key: const Key('invite-card'),
                leading: Avatar('${invite['business_name'] ?? ''}'),
                title: Text(
                  '${invite['business_name'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  t('Join as {role} with {email}', {
                    'role': roleName('${invite['role'] ?? ''}'),
                    'email': '${invite['email'] ?? ''}',
                  }),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_hasAccount)
              FormSection(
                children: [
                  Text(
                    t(
                      'This email already has an account. Enter its password '
                      'to join.',
                    ),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  PasswordInput(
                    t('Password'),
                    _password,
                    key: const Key('invite-password'),
                  ),
                ],
              )
            else
              FormSection(
                children: [
                  TextInput(
                    t('Your name'),
                    _name,
                    key: const Key('invite-name'),
                    capitalization: TextCapitalization.words,
                  ),
                  TextInput(
                    t('Mobile (optional)'),
                    _mobile,
                    keyboard: TextInputType.phone,
                  ),
                  PasswordInput(
                    t('New password'),
                    _password,
                    key: const Key('invite-password'),
                    hint: t('At least 8 characters'),
                  ),
                  PasswordInput(
                    t('Password again'),
                    _again,
                    key: const Key('invite-again'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// A shop role in plain words.
String roleName(String role) => switch (role) {
  'owner' => t('Owner'),
  'admin' => t('Admin'),
  'accountant' => t('Accountant'),
  _ => t('Staff'),
};

/// Your own name and mobile.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(
    text: SessionScope.read(context).userName,
  );
  final _mobile = TextEditingController();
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
    if (name.isEmpty) {
      setState(() => _error = t('Enter your name.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = SessionScope.read(context);
    final nav = Navigator.of(context);
    try {
      await session.api.task('Auth', 'updateProfile', {
        'name': name,
        if (_mobile.text.trim().isNotEmpty) 'mobile': _mobile.text.trim(),
      });
      await session.rename(name);
      if (mounted) showMessage(context, t('Your details are saved'));
      nav.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('My details'))),
    bottomNavigationBar: SaveBar(
      label: t('Save'),
      busy: _busy,
      onPressed: _save,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FormError(_error),
        FormSection(
          children: [
            TextInput(
              t('Your name'),
              _name,
              key: const Key('profile-name'),
              capitalization: TextCapitalization.words,
            ),
            TextInput(
              t('Mobile'),
              _mobile,
              key: const Key('profile-mobile'),
              keyboard: TextInputType.phone,
              hint: t('Leave empty to keep it as it is'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Changes your own password.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? problem;
    if (_current.text.isEmpty) {
      problem = t('Enter your current password.');
    } else if (_new.text.length < 8) {
      problem = t('The password needs at least 8 characters.');
    } else if (_new.text != _again.text) {
      problem = t('The two passwords are not the same.');
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('Auth', 'changePassword', {
        'current_password': _current.text,
        'password': _new.text,
        'password_confirmation': _again.text,
      });
      if (mounted) showMessage(context, t('Your password is changed'));
      nav.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Change password'))),
    bottomNavigationBar: SaveBar(
      label: t('Change password'),
      busy: _busy,
      onPressed: _save,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FormError(_error),
        FormSection(
          children: [
            PasswordInput(
              t('Current password'),
              _current,
              key: const Key('pw-current'),
            ),
            PasswordInput(
              t('New password'),
              _new,
              key: const Key('pw-new'),
              hint: t('At least 8 characters'),
            ),
            PasswordInput(
              t('New password again'),
              _again,
              key: const Key('pw-again'),
            ),
          ],
        ),
      ],
    ),
  );
}
