import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/events.dart';
import '../main.dart';
import '../theme.dart';
import 'bills_screen.dart';
import 'customers_screen.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'new_bill_screen.dart';
import '../core/strings.dart';

/// Bottom tabs: Home, Bills, the New bill button, Customers, More.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _tab = 0;
  Timer? _timer;

  /// How often to try sending sales saved while offline.
  static const _syncEvery = Duration(seconds: 45);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendSaved());
    _timer = Timer.periodic(_syncEvery, (_) => _sendSaved());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sendSaved();
  }

  /// Quietly sends sales kept on the phone, if any are waiting.
  Future<void> _sendSaved() async {
    if (!mounted) return;
    final session = SessionScope.read(context);
    if (session.offline.waitingCount == 0) return;
    final result = await session.offline.sync(session.api);
    if (result.sent > 0) notifyBillsChanged();
  }

  void _go(int tab) => setState(() => _tab = tab);

  void _newBill() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const NewBillScreen(),
      fullscreenDialog: true,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(onOpenTab: _go, onNewBill: _newBill),
          const BillsScreen(),
          const CustomersScreen(),
          const MoreScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 76,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NavItem(
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: t('Home'),
                active: _tab == 0,
                onTap: () => _go(0),
              ),
              _NavItem(
                icon: Icons.receipt_long_outlined,
                activeIcon: Icons.receipt_long_rounded,
                label: t('Bills'),
                active: _tab == 1,
                onTap: () => _go(1),
              ),
              Expanded(child: _NewBillButton(onTap: _newBill)),
              _NavItem(
                icon: Icons.people_alt_outlined,
                activeIcon: Icons.people_alt_rounded,
                label: t('Customers'),
                active: _tab == 2,
                onTap: () => _go(2),
              ),
              _NavItem(
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
                label: t('More'),
                active: _tab == 3,
                onTap: () => _go(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The centre action: a blue rounded square with a plus, labelled New bill.
class _NewBillButton extends StatelessWidget {
  const _NewBillButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: t('New bill'),
      excludeSemantics: true,
      child: InkWell(
        key: const Key('nav-new-bill'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x472945E6),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                t('New bill'),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : const Color(0xFF6B7280);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 56,
              height: 30,
              decoration: BoxDecoration(
                color: active ? AppColors.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(active ? activeIcon : icon, color: color, size: 23),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
