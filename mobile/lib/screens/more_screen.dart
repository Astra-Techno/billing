import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'business_picker.dart';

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
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out of AI Billing?'),
        content: const Text('Bills already saved stay on the server.'),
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
                const ListTile(
                  leading: Icon(Icons.print_outlined, color: AppColors.muted),
                  title: Text('Bluetooth printer'),
                  subtitle: Text('Coming in the next update'),
                  enabled: false,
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
