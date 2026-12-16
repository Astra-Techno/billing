import 'package:material_ui/material_ui.dart';

import 'core/session.dart';
import 'core/strings.dart';
import 'screens/business_picker.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session()..restore();
  runApp(BillingApp(session: session));
}

/// Makes the signed-in session available to every screen.
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({
    super.key,
    required Session session,
    required super.child,
  }) : super(notifier: session);

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// Reads the session without rebuilding when it changes.
  static Session read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

class BillingApp extends StatefulWidget {
  const BillingApp({super.key, required this.session});

  final Session session;

  @override
  State<BillingApp> createState() => _BillingAppState();
}

class _BillingAppState extends State<BillingApp> {
  Session get session => widget.session;

  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_relabel);
  }

  @override
  void dispose() {
    appLanguage.removeListener(_relabel);
    super.dispose();
  }

  /// Redraws every screen, open dialogs included, in the new language.
  /// Nothing is rebuilt from scratch, so the open screen, typed text and
  /// the bill being made all stay as they were.
  void _relabel() {
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    if (mounted) (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: session,
      child: MaterialApp(
        title: 'AI Billing',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const _Gate(),
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (!session.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!session.signedIn) return const LoginScreen();
    if (session.needsBusiness) return const BusinessPicker();
    // Key on the shop so switching shops starts every tab fresh.
    return AppShell(key: ValueKey(session.api.businessId));
  }
}
