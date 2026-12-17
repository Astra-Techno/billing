import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../theme.dart';
import 'challans.dart';
import 'credit_notes.dart';
import 'expenses.dart';
import 'gst_returns.dart';
import 'products_screen.dart';
import 'purchase_orders.dart';
import 'purchase_returns.dart';
import 'purchases.dart';
import 'quotes.dart';
import 'reports.dart';
import 'staff.dart';
import 'stock_screen.dart';
import 'timesheets.dart';

/// One way into an office page from More.
class OfficeLink {
  const OfficeLink(this.key, this.icon, this.title, this.subtitle, this.open);

  final String key;
  final IconData icon;
  final String Function() title;
  final String Function() subtitle;
  final Widget Function() open;
}

/// Groups of office pages, as the web app's side menu has them.
List<(String Function(), List<OfficeLink>)> officeGroups() => [
  (
    () => t('Sales documents'),
    [
      OfficeLink(
        'office-quotes',
        Icons.request_quote_outlined,
        () => t('Quotes'),
        () => t('Quotes and proforma invoices, then bill them'),
        () => const QuotesScreen(),
      ),
      OfficeLink(
        'office-credit-notes',
        Icons.assignment_return_outlined,
        () => t('Credit notes'),
        () => t('Returns and money taken off a bill'),
        () => const CreditNotesScreen(),
      ),
      OfficeLink(
        'office-challans',
        Icons.local_shipping_outlined,
        () => t('Delivery challans'),
        () => t('Goods sent out before the bill'),
        () => const ChallansScreen(),
      ),
    ],
  ),
  (
    () => t('Purchases'),
    [
      OfficeLink(
        'office-purchases',
        Icons.shopping_cart_outlined,
        () => t('Purchase bills'),
        () => t('Bills from suppliers, stock in and payments'),
        () => const PurchasesScreen(),
      ),
      OfficeLink(
        'office-orders',
        Icons.assignment_outlined,
        () => t('Purchase orders'),
        () => t('Orders sent to suppliers'),
        () => const PurchaseOrdersScreen(),
      ),
      OfficeLink(
        'office-purchase-returns',
        Icons.keyboard_return_rounded,
        () => t('Purchase returns'),
        () => t('Goods sent back to suppliers'),
        () => const PurchaseReturnsScreen(),
      ),
    ],
  ),
  (
    () => t('Money and staff'),
    [
      OfficeLink(
        'office-expenses',
        Icons.receipt_outlined,
        () => t('Expenses'),
        () => t('Rent, bills and other money spent'),
        () => const ExpensesScreen(),
      ),
      OfficeLink(
        'office-staff',
        Icons.badge_outlined,
        () => t('Staff and salaries'),
        () => t('People you pay and each month\'s salaries'),
        () => const StaffScreen(),
      ),
      OfficeLink(
        'office-timesheets',
        Icons.schedule_rounded,
        () => t('Timesheets'),
        () => t('Hours worked, and approving them'),
        () => const TimesheetsScreen(),
      ),
      OfficeLink(
        'office-reports',
        Icons.insights_rounded,
        () => t('Reports'),
        () => t('Sales, expenses, money in and unpaid bills'),
        () => const ReportsScreen(),
      ),
      OfficeLink(
        'office-gst',
        Icons.account_balance_outlined,
        () => t('GST returns'),
        () => t('Make the GSTR-1 file for the portal'),
        () => const GstReturnsScreen(),
      ),
    ],
  ),
  (
    () => t('Items and stock'),
    [
      OfficeLink(
        'office-products',
        Icons.inventory_2_outlined,
        () => t('Items and prices'),
        () => t('Add items, change prices, GST and barcodes'),
        () => const ProductsScreen(),
      ),
      OfficeLink(
        'office-stock',
        Icons.warehouse_outlined,
        () => t('Stock'),
        () => t('Counts, low stock and moving stock between places'),
        () => const StockScreen(),
      ),
    ],
  ),
];

/// The office pages on More, one card per group.
class OfficeMenu extends StatelessWidget {
  const OfficeMenu({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (title, links) in officeGroups()) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
          child: Text(
            title(),
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              for (final l in links)
                ListTile(
                  key: Key(l.key),
                  leading: Icon(l.icon, color: AppColors.primary),
                  title: Text(l.title()),
                  subtitle: Text(l.subtitle()),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => l.open())),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
      ],
    ],
  );
}

/// The office pages a shop opens most, as big buttons at the top of More,
/// so day-to-day work comes before the settings.
const everydayKeys = [
  'office-products',
  'office-stock',
  'office-purchases',
  'office-expenses',
  'office-reports',
  'office-quotes',
];

/// Short names for the big buttons, which have less room than a list row.
String Function() _shortTitle(OfficeLink l) => switch (l.key) {
  'office-products' => () => t('Items'),
  'office-purchases' => () => t('Purchases'),
  _ => l.title,
};

class EverydayShortcuts extends StatelessWidget {
  const EverydayShortcuts({super.key});

  @override
  Widget build(BuildContext context) {
    final byKey = {
      for (final (_, links) in officeGroups())
        for (final l in links) l.key: l,
    };
    final links = [for (final k in everydayKeys) byKey[k]!];
    // Rows of three that grow with the text (Tamil names run longer), not a
    // grid of fixed boxes, and nothing here scrolls on its own.
    return Column(
      children: [
        for (var i = 0; i < links.length; i += 3)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 3; j++) ...[
                    if (j > i) const SizedBox(width: 10),
                    Expanded(
                      child: j < links.length
                          ? _Shortcut(links[j])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.link);

  final OfficeLink link;

  @override
  Widget build(BuildContext context) => Card(
    key: Key('quick-${link.key.replaceFirst('office-', '')}'),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => link.open())),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(link.icon, color: AppColors.primary),
            ),
            const SizedBox(height: 8),
            Text(
              _shortTitle(link)(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}
