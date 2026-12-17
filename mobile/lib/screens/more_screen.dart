import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin.dart';
import 'business_picker.dart';
import 'office/settings.dart';
import 'devices_screen.dart';
import 'office/office_menu.dart';
import 'printer_screen.dart';
import 'shift_screen.dart';
import 'waiting_bills_screen.dart';
import '../core/strings.dart';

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
        title: Text(t('Sign out of AI Billing?')),
        content: Text(
          waiting == 0
              ? t('Bills already saved stay on the server.')
              : plural(
                  waiting,
                  '{n} sale is still on this phone, waiting for internet. '
                      'It stays here and sends the next time someone signs in '
                      'to this shop on this phone.',
                  '{n} sales are still on this phone, waiting for internet. '
                      'They stay here and send the next time someone signs in '
                      'to this shop on this phone.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Sign out')),
          ),
        ],
      ),
    );
    if (yes == true) await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final shop = session.business?.name ?? t('Your shop');
    return Scaffold(
      appBar: AppBar(title: Text(t('More'))),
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
          // Day-to-day work first, so More doesn't open on settings.
          _Heading(t('Everyday work')),
          const EverydayShortcuts(),
          _Heading(t('At the counter')),
          Card(
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: session.printer,
                  builder: (context, _) => ListTile(
                    leading: const Icon(
                      Icons.print_outlined,
                      color: AppColors.primary,
                    ),
                    title: Text(t('Bluetooth printer')),
                    subtitle: Text(
                      session.printer.printer?.name ?? t('Not set up yet'),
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
                      title: Text(t('Sales saved on this phone')),
                      subtitle: Text(
                        n == 0
                            ? t('All sent')
                            : t('{n} waiting for internet', {'n': n}),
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
                      title: Text(t('Cashier shift')),
                      subtitle: Text(
                        shift.isOpen
                            ? t('Open since {time}', {
                                'time': openedWhen(shift.shift!['opened_at']),
                              })
                            : t('Not open'),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ShiftScreen()),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const OfficeMenu(),
          _Heading(t('Shop and app')),
          Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('more-settings'),
                  leading: const Icon(
                    Icons.settings_outlined,
                    color: AppColors.primary,
                  ),
                  title: Text(t('Settings')),
                  subtitle: Text(
                    t('Shop details, team, counters and your password'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                if (session.superAdmin)
                  ListTile(
                    key: const Key('more-admin'),
                    leading: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: AppColors.primary,
                    ),
                    title: Text(t('Admin')),
                    subtitle: Text(t('Every shop, user and desktop licence')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AdminScreen()),
                    ),
                  ),
                ListTile(
                  key: const Key('more-switch-shop'),
                  leading: const Icon(
                    Icons.storefront_outlined,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    session.businesses.length > 1
                        ? t('Switch shop')
                        : t('Add a shop'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const BusinessPicker(inSheet: true),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.devices_outlined,
                    color: AppColors.primary,
                  ),
                  title: Text(t('Signed-in devices')),
                  subtitle: Text(t('Sign out an old or lost phone')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DevicesScreen()),
                  ),
                ),
                ListTile(
                  key: const Key('more-language'),
                  leading: const Icon(
                    Icons.translate_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(t('Language')),
                  subtitle: Text(appLanguage.value.nativeName),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => chooseLanguage(context),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.open_in_browser_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(t('Open the full web app')),
                  subtitle: Text(t('Logo, print layouts and e-way bills')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => launchUrl(
                    webAppFor(session.api.baseUrl),
                    mode: LaunchMode.externalApplication,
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
              title: Text(
                t('Sign out'),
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

/// A small grey title over a group of rows on More.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Asks which language to show and switches the whole app to it.
Future<void> chooseLanguage(BuildContext context) async {
  final picked = await showDialog<AppLanguage>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(t('Language')),
      children: [
        for (final lang in AppLanguage.values)
          SimpleDialogOption(
            key: Key('language-${lang.code}'),
            onPressed: () => Navigator.pop(ctx, lang),
            child: Row(
              children: [
                Icon(
                  lang == appLanguage.value
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Text(lang.nativeName, style: const TextStyle(fontSize: 17)),
              ],
            ),
          ),
      ],
    ),
  );
  if (picked != null && picked != appLanguage.value) {
    await setLanguage(picked);
  }
}
