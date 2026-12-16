import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'bills_screen.dart';
import 'customers_screen.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'new_bill_screen.dart';

/// Bottom tabs: Home, Bills, the big New bill action, Customers, More.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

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
          height: 72,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                label: 'Home',
                active: _tab == 0,
                onTap: () => _go(0),
              ),
              _NavItem(
                icon: Icons.receipt_long_rounded,
                label: 'Bills',
                active: _tab == 1,
                onTap: () => _go(1),
              ),
              Expanded(
                child: Center(
                  child: Semantics(
                    button: true,
                    label: 'New bill',
                    child: InkWell(
                      onTap: _newBill,
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(99),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x332945E6),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                              SizedBox(width: 2),
                              Text(
                                'Bill',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _NavItem(
                icon: Icons.people_alt_rounded,
                label: 'Customers',
                active: _tab == 2,
                onTap: () => _go(2),
              ),
              _NavItem(
                icon: Icons.menu_rounded,
                label: 'More',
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

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.muted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: active ? AppColors.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Icon(icon, color: color, size: 24),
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
