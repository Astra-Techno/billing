import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'business_picker.dart';
import 'devices_screen.dart';
import 'printer_screen.dart';
import 'shift_screen.dart';
import 'waiting_bills_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  /// The web app lives next to the API, e.g. https://shop.example.com/api → https://shop.example.com.
  static Uri webAppFor(String apiUrl) {
    final u = Uri.parse(apiUrl);
    final path = u.path.replaceFirst(RegExp(r'/api/?$'), '/');
    return u.replace(path: path.isEmpty ? '/' : path);
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final session = SessionScope.read(context);
    final waiting = session.offline.bills.length;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out of AI Billing?'),
        content: Text(
          waiting == 0
              ? 'Bills already saved stay on the server.'
              : '$waiting ${waiting == 1 ? 'sale is' : 'sales are'} still on this phone, '
                    'waiting for internet. They stay here and send the next time '
                    'someone signs in to this shop on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (yes == true) await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final shop = session.business?.name ?? 'Your shop';
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Avatar(shop, size: 52),
              title: Text(
                shop,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(session.userName),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                if (session.businesses.length > 1)
                  ListTile(
                    leading: const Icon(
                      Icons.storefront_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Switch shop'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const BusinessPicker(inSheet: true),
                      ),
                    ),
                  ),
                ListTile(
                  leading: const Icon(
                    Icons.open_in_browser_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Open the full web app'),
                  subtitle: const Text(
                    'Reports, GST returns, settings and more',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => launchUrl(
                    webAppFor(session.api.baseUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                ListenableBuilder(
                  listenable: session.printer,
                  builder: (context, _) => ListTile(
                    leading: const Icon(
                      Icons.print_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Bluetooth printer'),
                    subtitle: Text(
                      session.printer.printer?.name ?? 'Not set up yet',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PrinterScreen()),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: session.offline,
                  builder: (context, _) {
                    final n = session.offline.bills.length;
                    return ListTile(
                      leading: const Icon(
                        Icons.cloud_upload_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text('Sales saved on this phone'),
                      subtitle: Text(
                        n == 0 ? 'All sent' : '$n waiting for internet',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const WaitingBillsScreen(),
                        ),
                      ),
                    );
                  },
                ),
                ListenableBuilder(
                  listenable: session.shift,
                  builder: (context, _) {
                    final shift = session.shift;
                    if (!shift.supported) return const SizedBox.shrink();
                    return ListTile(
                      leading: const Icon(
                        Icons.point_of_sale_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text('Cashier shift'),
                      subtitle: Text(
                        shift.isOpen
                            ? 'Open since ${openedWhen(shift.shift!['opened_at'])}'
                            : 'Not open',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ShiftScreen()),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.devices_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text('Signed-in devices'),
                  subtitle: const Text('Sign out an old or lost phone'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DevicesScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.logout_rounded,
                color: AppColors.danger,
              ),
              title: const Text(
                'Sign out',
                style: TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => _confirmSignOut(context),
            ),
          ),
        ],
      ),
    );
  }
}
