import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import 'account.dart';
import '../core/session.dart';
import '../main.dart';
import '../theme.dart';
import '../core/strings.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final TextEditingController _url;
  bool _busy = false;
  bool _showServer = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: SessionScope.read(context).api.baseUrl);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = t('Enter your email and password.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.read(context)
          .signIn(url: _url.text, email: _email.text, password: _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
                const Spacer(),
                // Lets someone who reads Tamil switch before signing in.
                TextButton.icon(
                  key: const Key('login-language'),
                  onPressed: () => setLanguage(
                    appLanguage.value == AppLanguage.tamil
                        ? AppLanguage.english
                        : AppLanguage.tamil,
                  ),
                  icon: const Icon(Icons.translate_rounded),
                  label: Text(
                    appLanguage.value == AppLanguage.tamil
                        ? AppLanguage.english.nativeName
                        : AppLanguage.tamil.nativeName,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),
            Text(
              t('Welcome to AI Billing'),
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              t('Sign in with the same account you use on the web.'),
              style: TextStyle(fontSize: 16, color: AppColors.muted),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: t('Email'),
                prefixIcon: Icon(Icons.mail_outline),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: _hidePassword,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: t('Password'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _hidePassword
                      ? t('Show password')
                      : t('Hide password'),
                  icon: Icon(
                    _hidePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _hidePassword = !_hidePassword),
                ),
              ),
            ),
            if (_showServer) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: t('Server address'),
                  prefixIcon: Icon(Icons.dns_outlined),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(t('Sign in')),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('login-register'),
              onPressed: _busy
                  ? null
                  : () => _open(RegisterScreen(url: _url.text)),
              child: Text(t('New here? Create an account')),
            ),
            Center(
              child: TextButton(
                key: const Key('login-invite'),
                onPressed: _busy
                    ? null
                    : () => _open(JoinInviteScreen(url: _url.text)),
                child: Text(t('I have an invite link')),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _showServer = !_showServer;
                  if (!_showServer && _url.text.trim().isEmpty) {
                    _url.text = defaultApiUrl;
                  }
                }),
                child: Text(
                  _showServer
                      ? t('Hide server address')
                      : t('Use a different server'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
