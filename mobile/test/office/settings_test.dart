import 'dart:convert';

import 'package:ai_billing/main.dart';
import 'package:ai_billing/screens/account.dart';
import 'package:ai_billing/screens/admin.dart';
import 'package:ai_billing/screens/more_screen.dart';
import 'package:ai_billing/screens/office/counters.dart';
import 'package:ai_billing/screens/office/settings.dart';
import 'package:ai_billing/screens/office/team.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';
import 'purchases_test.dart' show opener;

Map<String, dynamic> signedIn({bool admin = false}) => {
  'token': 'new-token',
  'user': {'name': 'Mathi', 'is_super_admin': admin ? 1 : 0},
  'businesses': [
    {'id': 9, 'name': 'Mathi Stores', 'role': 'owner'},
  ],
  'business_id': 9,
};

Future<void> open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('form-save')));
  await tester.pumpAndSettle();
}

Future<void> pickState(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Tamil Nadu').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('create an account and its first shop', (tester) async {
    final server = OfficeServer()..on('register', (_) => signedIn());
    await pumpOffice(
      tester,
      opener(const RegisterScreen(url: 'https://shop.test/api')),
      server: server,
    );
    await open(tester);
    await tester.enterText(find.byKey(const Key('reg-name')), 'Mathi');
    await tester.enterText(find.byKey(const Key('reg-email')), 'm@shop.in');
    await tester.enterText(find.byKey(const Key('reg-mobile')), '9876543210');
    await tester.enterText(find.byKey(const Key('reg-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('reg-again')), 'secret124');
    await save(tester);
    expect(find.text('The two passwords are not the same.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('reg-again')), 'secret123');
    await save(tester);
    expect(find.text('Step 2 of 2: about your shop'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('shop-name')), 'Mathi Stores');
    await save(tester);
    expect(
      find.text('Choose the shop\'s state. GST on bills depends on it.'),
      findsOneWidget,
    );
    await pickState(tester, 'shop-state');
    await save(tester);

    final sent = server.posts('register').single.body;
    expect(sent['name'], 'Mathi');
    expect(sent['email'], 'm@shop.in');
    expect(sent['password_confirmation'], 'secret123');
    expect(sent['business_name'], 'Mathi Stores');
    expect(sent['state_id'], 33);
    expect(sent['device_name'], isNotEmpty);
    expect(find.text('open'), findsOneWidget);
    final session = SessionScope.read(tester.element(find.text('open')));
    expect(session.api.token, 'new-token');
    expect(session.business?.name, 'Mathi Stores');
  });

  testWidgets('joining by invite with an existing account asks only its '
      'password', (tester) async {
    final token = 'ab12' * 8;
    final server = OfficeServer()
      ..on(
        'guest-task/Invite/check',
        (_) => {
          'business_name': 'Kumar Traders',
          'role': 'staff',
          'email': 'm@shop.in',
          'user_exists': true,
        },
      )
      ..on('guest-task/Invite/accept', (c) {
        return c.body['password'] == 'right-one'
            ? signedIn()
            : 'You already have an account. Enter its password to join.';
      });
    await pumpOffice(
      tester,
      opener(const JoinInviteScreen(url: 'https://shop.test/api')),
      server: server,
    );
    await open(tester);
    await tester.enterText(
      find.byKey(const Key('invite-link')),
      'Join here: https://app.test/accept-invite/$token',
    );
    await save(tester);
    expect(server.posts('guest-task/Invite/check').single.body['token'], token);
    expect(find.byKey(const Key('invite-card')), findsOneWidget);
    expect(find.byKey(const Key('invite-name')), findsNothing);
    expect(find.byKey(const Key('invite-password')), findsOneWidget);

    await save(tester);
    expect(find.text('Enter your password.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('invite-password')), 'wrong');
    await save(tester);
    expect(
      find.text('You already have an account. Enter its password to join.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('invite-password')),
      'right-one',
    );
    await save(tester);
    final sent = server.posts('guest-task/Invite/accept').last.body;
    expect(sent['token'], token);
    expect(sent['password'], 'right-one');
    expect(sent.containsKey('name'), isFalse);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('add another shop and switch to it', (tester) async {
    final server = OfficeServer()
      ..on('task/Business/setup', (_) => {'business_id': 12, 'name': 'Branch'})
      ..on('switch-business', (_) => {'token': 'branch-token'});
    await pumpOffice(
      tester,
      opener(const AddShopScreen()),
      server: server,
      role: 'owner',
    );
    await open(tester);
    await tester.enterText(find.byKey(const Key('shop-name')), 'Branch');
    await pickState(tester, 'shop-state');
    await save(tester);
    expect(find.text('Enter the shop\'s mobile number.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('shop-mobile')), '9000000000');
    await tester.enterText(find.byKey(const Key('shop-gstin')), '33ABC');
    await save(tester);
    expect(find.text('A GSTIN has 15 letters and numbers.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('shop-gstin')), '');
    await save(tester);

    final sent = server.posts('task/Business/setup').single.body;
    expect(sent['name'], 'Branch');
    expect(sent['mobile'], '9000000000');
    expect(server.posts('switch-business').single.body['business_id'], 12);
    final session = SessionScope.read(tester.element(find.text('open')));
    expect(session.api.businessId, 12);
    expect(session.businesses.map((b) => b.name), contains('Branch'));
  });

  testWidgets('staff see only their own settings', (tester) async {
    await pumpOffice(tester, const SettingsScreen(), role: 'staff');
    expect(find.byKey(const Key('settings-me')), findsOneWidget);
    expect(find.byKey(const Key('settings-password')), findsOneWidget);
    expect(find.byKey(const Key('settings-team')), findsNothing);
    expect(find.byKey(const Key('settings-gst')), findsNothing);
  });

  testWidgets('GST details are checked, then saved', (tester) async {
    final server = OfficeServer()
      ..on('item/Business', (_) => {'name': 'Shop', 'gstin': '', 'pan': ''})
      ..on('task/Business/updateGst', (_) => null);
    await pumpOffice(
      tester,
      opener(const ShopDetailsScreen(ShopPart.gst)),
      server: server,
      role: 'owner',
    );
    await open(tester);
    await tester.enterText(find.byKey(const Key('shop-gstin')), '33abc');
    await save(tester);
    expect(server.posts('task/Business/updateGst'), isEmpty);
    await tester.enterText(
      find.byKey(const Key('shop-gstin')),
      '33aabcu9603r1z6',
    );
    await tester.enterText(find.byKey(const Key('shop-pan')), 'aabcu9603r');
    await save(tester);
    final sent = server.posts('task/Business/updateGst').single.body;
    expect(sent['gstin'], '33AABCU9603R1Z6');
    expect(sent['pan'], 'AABCU9603R');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('bill settings save notes and only the changed number series', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'item/Business',
        (_) => {
          'name': 'Shop',
          'mobile': '9000000000',
          'invoice_notes': 'Thank you',
          'draft_invoice_number_enabled': 0,
        },
      )
      ..on(
        'task/Sequence/list',
        (_) => {
          'invoice': {'prefix': 'INV', 'next_number': 41, 'padding': 4},
          'quote': {'prefix': 'QTE', 'next_number': 3, 'padding': 4},
          'credit_note': {'prefix': 'CN', 'next_number': 1, 'padding': 4},
          'po': {'prefix': 'PO', 'next_number': 1, 'padding': 4},
          'dc': {'prefix': 'DC', 'next_number': 1, 'padding': 4},
          'pi': {'prefix': 'PI', 'next_number': 1, 'padding': 4},
        },
      )
      ..on('task/Business/updateProfile', (_) => null)
      ..on('task/Sequence/update', (_) => null);
    await pumpOffice(
      tester,
      opener(const ShopDetailsScreen(ShopPart.bills)),
      server: server,
      role: 'owner',
    );
    await open(tester);
    expect(find.text('Thank you'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('shop-invoice_terms')),
      'No returns',
    );
    await tester.ensureVisible(find.byKey(const Key('series-invoice-prefix')));
    await tester.enterText(
      find.byKey(const Key('series-invoice-prefix')),
      'mts',
    );
    await save(tester);

    final profile = server.posts('task/Business/updateProfile').single.body;
    expect(profile['name'], 'Shop');
    expect(profile['mobile'], '9000000000');
    expect(profile['invoice_terms'], 'No returns');
    final series = server.posts('task/Sequence/update');
    expect(series, hasLength(1));
    expect(series.single.body['type'], 'invoice');
    expect(series.single.body['prefix'], 'MTS');
    expect(series.single.body.containsKey('next_number'), isFalse);
  });

  testWidgets('features keep switches this phone does not know', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'task/Settings/get',
        (_) => {
          'features': jsonEncode({'quotes': true, 'loyalty': true}),
        },
      )
      ..on('task/Settings/save', (_) => null);
    await pumpOffice(
      tester,
      opener(const FeaturesScreen()),
      server: server,
      role: 'owner',
    );
    await open(tester);
    await tester.tap(find.byKey(const Key('feature-quotes')));
    await tester.pumpAndSettle();
    await save(tester);
    final sent = server.posts('task/Settings/save').single.body;
    final features = jsonDecode(sent['settings']['features'] as String);
    expect(features['quotes'], isFalse);
    expect(features['loyalty'], isTrue);
    expect(features['reports'], isTrue);
  });

  testWidgets('add a tax rate and make it the usual one', (tester) async {
    final rates = <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'GST 18%',
        'rate': 18,
        'cgst_rate': 9,
        'sgst_rate': 9,
        'igst_rate': 18,
        'is_default': 1,
      },
    ];
    final server = OfficeServer()
      ..on('list/TaxRate', (_) => rates)
      ..on('task/TaxRate/create', (c) {
        rates.add({
          'id': 2,
          'name': c.body['name'],
          'rate': c.body['rate'],
          'cgst_rate': 2.5,
          'sgst_rate': 2.5,
          'igst_rate': 5,
          'is_default': 0,
        });
        return {'id': 2};
      })
      ..on('task/TaxRate/setDefault', (_) => null);
    await pumpOffice(tester, const TaxRatesScreen(), server: server);
    await tester.tap(find.byKey(const Key('tax-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tax-name')), 'GST 5%');
    await tester.enterText(find.byKey(const Key('tax-rate')), '150');
    await tester.tap(find.byKey(const Key('tax-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name and a rate from 0 to 100.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('tax-rate')), '5');
    await tester.tap(find.byKey(const Key('tax-save')));
    await tester.pumpAndSettle();
    expect(server.posts('task/TaxRate/create').single.body['rate'], 5);
    expect(find.text('GST 5%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tax-menu-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make it the usual rate'));
    await tester.pumpAndSettle();
    expect(server.posts('task/TaxRate/setDefault').single.body['id'], 2);
  });

  testWidgets('add a staff member who can see bills and add them', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on(
        'task/Staff/list',
        (_) => {
          'members': [
            {'id': 1, 'name': 'Owner', 'email': 'o@s.in', 'role': 'owner'},
          ],
        },
      )
      ..on(
        'task/Inventory/overview',
        (_) => {
          'locations': [
            {'id': 1, 'name': 'Main shop', 'active': 1},
            {'id': 2, 'name': 'Godown', 'active': 1},
          ],
        },
      )
      ..on('task/Staff/create', (_) => {'user_id': 4});
    await pumpOffice(tester, const TeamScreen(), server: server, role: 'owner');
    expect(find.byKey(const Key('member-remove-1')), findsNothing);
    await tester.tap(find.byKey(const Key('team-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('member-name')), 'Ravi');
    await tester.enterText(find.byKey(const Key('member-email')), 'r@s.in');
    await tester.enterText(find.byKey(const Key('member-password')), '12345');
    await save(tester);
    expect(
      find.text('Give them a password of at least 6 characters.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('member-password')), '123456');
    await tester.tap(find.byKey(const Key('perm-invoices.create')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('place-2')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('place-2')));
    await tester.pumpAndSettle();
    await save(tester);
    final sent = server.posts('task/Staff/create').single.body;
    expect(sent['role'], 'staff');
    expect((sent['permissions'] as List).toSet(), {
      'dashboard',
      'invoices',
      'invoices.create',
    });
    expect(sent['location_ids'], [2]);
  });

  testWidgets('an invite link is made and shown, not sent', (tester) async {
    final server = OfficeServer()
      ..on('task/Staff/list', (_) => {'members': []})
      ..on(
        'task/Business/inviteMember',
        (_) => {'invitation_token': 'f00d' * 10, 'email': 'k@s.in'},
      );
    await pumpOffice(tester, const TeamScreen(), server: server, role: 'owner');
    await tester.tap(find.byKey(const Key('team-invite')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('invite-email')), 'k@s.in');
    await tester.tap(find.byKey(const Key('invite-make')));
    await tester.pumpAndSettle();
    expect(server.posts('task/Business/inviteMember').single.body, {
      'email': 'k@s.in',
      'role': 'staff',
    });
    final link = tester
        .widget<SelectableText>(find.byKey(const Key('invite-link-text')))
        .data;
    expect(link, 'https://shop.test/accept-invite/${'f00d' * 10}');
  });

  testWidgets('a waiting counter PC is let in to a counter', (tester) async {
    final server = OfficeServer()
      ..on(
        'task/BillingCounter/overview',
        (_) => {
          'counters': [
            {
              'id': 3,
              'name': 'Front',
              'code': 'C01',
              'active': 1,
              'device_count': 0,
            },
          ],
          'devices': [
            {'id': 8, 'device_name': 'Till PC', 'status': 'pending'},
          ],
          'locations': [],
        },
      )
      ..on('task/CashierShift/history', (_) => [])
      ..on('task/BillingCounter/approvePairing', (_) => null);
    await pumpOffice(tester, const CountersScreen(), server: server);
    expect(find.text('Front (C01)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('device-menu-8')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Let it bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-counter-3')));
    await tester.pumpAndSettle();
    expect(server.posts('task/BillingCounter/approvePairing').single.body, {
      'device_id': 8,
      'counter_id': 3,
    });
  });

  testWidgets('admins suspend a user only after saying yes', (tester) async {
    final server = OfficeServer()
      ..on('task/Admin/stats', (_) => {'total_businesses': 4})
      ..on('task/Admin/businesses', (_) => [])
      ..on(
        'task/Admin/users',
        (_) => [
          {'id': 6, 'name': 'Kumar', 'email': 'k@s.in', 'active': 1},
        ],
      )
      ..on('task/Admin/toggleUser', (_) => {'active': 0})
      ..on('task/Admin/desktopLicenses', (_) => [])
      ..on('task/Admin/desktopActivationRequests', (_) => []);
    await pumpOffice(tester, const AdminScreen(), server: server);
    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin-tab-users')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-user-on-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.posts('task/Admin/toggleUser'), isEmpty);
    await tester.tap(find.byKey(const Key('admin-user-on-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspend'));
    await tester.pumpAndSettle();
    expect(server.posts('task/Admin/toggleUser').single.body, {'user_id': 6});
    expect(
      tester.widget<Switch>(find.byKey(const Key('admin-user-on-6'))).value,
      isFalse,
    );
  });

  testWidgets('More shows Admin only to platform admins', (tester) async {
    await pumpOffice(tester, const MoreScreen(), role: 'owner');
    await tester.scrollUntilVisible(
      find.byKey(const Key('more-settings')),
      300,
    );
    expect(find.byKey(const Key('more-settings')), findsOneWidget);
    expect(find.byKey(const Key('more-switch-shop')), findsOneWidget);
    expect(find.byKey(const Key('more-admin')), findsNothing);
    final session = SessionScope.read(tester.element(find.byType(MoreScreen)));
    session.superAdmin = true;
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more-admin')), findsOneWidget);
  });
}
