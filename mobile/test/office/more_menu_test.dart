import 'package:ai_billing/screens/more_screen.dart';
import 'package:ai_billing/screens/office/office_menu.dart';
import 'package:ai_billing/screens/office/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';

/// The title of the page on top.
String? topTitle(WidgetTester tester) =>
    (tester.widgetList<AppBar>(find.byType(AppBar)).last.title as Text?)?.data;

void main() {
  testWidgets('More opens on everyday work, with settings below it', (
    tester,
  ) async {
    await pumpOffice(tester, const MoreScreen(), role: 'owner');
    expect(find.text('Everyday work'), findsOneWidget);
    expect(find.byKey(const Key('quick-products')), findsOneWidget);
    expect(find.byKey(const Key('quick-stock')), findsOneWidget);
    // Settings is further down, after the office pages.
    expect(find.byKey(const Key('more-settings')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('more-settings')),
      300,
    );
    expect(find.byKey(const Key('quick-stock')), findsNothing);
  });

  testWidgets('each everyday button opens its own page', (tester) async {
    await pumpOffice(tester, const MoreScreen(), role: 'owner');
    final expected = {
      'quick-products': 'Items and prices',
      'quick-stock': 'Stock',
      'quick-purchases': 'Purchase bills',
      'quick-expenses': 'Expenses',
      'quick-reports': 'Reports',
      'quick-quotes': 'Quotes',
    };
    for (final MapEntry(:key, :value) in expected.entries) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing, reason: key);
      expect(topTitle(tester), value, reason: key);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('no office link on More opens Settings', (tester) async {
    await pumpOffice(tester, const MoreScreen(), role: 'owner');
    for (final (_, links) in officeGroups()) {
      for (final l in links) {
        final f = find.byKey(Key(l.key));
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsNothing, reason: l.key);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }
  });
}
