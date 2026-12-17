import 'package:ai_billing/screens/more_screen.dart';
import 'package:ai_billing/screens/office/locations_screen.dart';
import 'package:ai_billing/screens/office/products_screen.dart';
import 'package:ai_billing/screens/office/stock_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';

Finder field(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

final rice = {
  'id': 11,
  'type': 'product',
  'name': 'Ponni rice 5 kg',
  'pos_category': 'Rice',
  'hsn_sac': '1006',
  'unit': 'Bag',
  'price': 420,
  'price_includes_tax': 1,
  'purchase_price': 360,
  'mrp': 450,
  'discount_type': 'percent',
  'discount_value': 0,
  'tax_rate_id': 2,
  'gst_rate': 5,
  'sku': 'RICE5',
  'barcode': '8901234567890',
  'track_stock': 1,
  'reorder_level': 10,
  'batch_tracking': 1,
  'expiry_tracking': 0,
  'serial_tracking': 0,
  'active': 1,
};

OfficeServer productServer() => OfficeServer()
  ..on(
    'all/TaxRate',
    (_) => [
      {'id': 1, 'name': 'GST 0%', 'rate': 0},
      {'id': 2, 'name': 'GST 5%', 'rate': 5},
      {'id': 3, 'name': 'GST 18%', 'rate': 18, 'is_default': 1},
    ],
  )
  ..on('list/Product', (_) => [rice])
  ..on('item/Product', (_) => rice)
  ..on(
    'task/Product/loadForm',
    (_) => {
      'locations': [],
      'product_locations': [
        {'location_id': 2, 'price': 430, 'tax_rate_id': null, 'stock': 4},
      ],
    },
  );

final overview = {
  'settings': {'inventory_mode': 'warn', 'inventory_advanced': 1},
  'defaultId': 1,
  'locations': [
    {
      'id': 1,
      'name': 'Main shop',
      'type': 'shop',
      'is_default': 1,
      'active': 1,
    },
    {
      'id': 2,
      'name': 'Back godown',
      'type': 'godown',
      'is_default': 0,
      'active': 1,
    },
  ],
  'stock': [
    {
      'product_id': 11,
      'name': 'Ponni rice 5 kg',
      'unit': 'Bag',
      'location_id': 1,
      'location_name': 'Main shop',
      'quantity': 4,
      'reorder_level': 10,
      'batch_tracking': 0,
      'expiry_tracking': 0,
    },
    {
      'product_id': 12,
      'name': 'Groundnut oil 1 L',
      'unit': 'Nos',
      'location_id': 1,
      'location_name': 'Main shop',
      'quantity': 40,
      'reorder_level': 5,
    },
  ],
  'summary': {'products': 2, 'low': 1, 'out': 0, 'value': 15000},
  'movements': [
    {
      'product_name': 'Ponni rice 5 kg',
      'movement_type': 'sale',
      'location_name': 'Main shop',
      'quantity': -2,
      'occurred_at': '2026-12-16 10:00:00',
    },
  ],
  'transfers': [
    {
      'id': 3,
      'transfer_no': 'TR-20261216-0003',
      'from_name': 'Back godown',
      'to_name': 'Main shop',
      'transfer_date': '2026-12-16',
      'status': 'draft',
    },
  ],
};

void main() {
  testWidgets('More leads to items and stock', (tester) async {
    await pumpOffice(tester, const MoreScreen(), server: productServer());
    expect(find.byKey(const Key('office-products')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('office-products')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('office-products')));
    await tester.pumpAndSettle();
    expect(find.byType(ProductsScreen), findsOneWidget);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);
  });

  testWidgets('change an item keeps its shop prices and codes', (tester) async {
    final server = productServer()..on('task/Product/update', (_) => {});
    await pumpOffice(tester, const ProductsScreen(), server: server);
    await tester.tap(find.byKey(const Key('product-11')));
    await tester.pumpAndSettle();
    expect(find.text('GST 5%'), findsOneWidget);
    await tester.enterText(field('product-price'), '440');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();

    final body = server.posts('task/Product/update').single.body;
    expect(body['id'], 11);
    expect(body['price'], 440);
    expect(body['price_includes_tax'], true);
    expect(body['tax_rate_id'], 2);
    expect(body['sku'], 'RICE5');
    expect(body['barcode'], '8901234567890');
    expect(body['mrp'], 450);
    expect(body['track_stock'], true);
    expect(body['batch_tracking'], true);
    expect(body['is_active'], true);
    expect(body['locations'], [
      {'location_id': 2, 'price': 430, 'tax_rate_id': null},
    ]);
    expect(find.byType(ProductsScreen), findsOneWidget);
  });

  testWidgets('add a service with the default GST and a new barcode', (
    tester,
  ) async {
    final server = productServer()
      ..on('task/Product/generateBarcode', (_) => {'barcode': '2000005123457'})
      ..on('task/Product/create', (_) => {'product_id': 20});
    await pumpOffice(tester, const ProductFormScreen(), server: server);
    expect(find.text('GST 18%'), findsOneWidget);
    await tester.tap(find.text('Service'));
    await tester.pumpAndSettle();
    expect(find.text('Keep count of stock'), findsNothing);
    await tester.enterText(field('product-name'), 'Home delivery');
    await tester.enterText(field('product-price'), '30');
    await tester.ensureVisible(find.byKey(const Key('product-new-barcode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-new-barcode')));
    await tester.pumpAndSettle();
    expect(find.text('2000005123457'), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();

    final body = server.posts('task/Product/create').single.body;
    expect(body['type'], 'service');
    expect(body['name'], 'Home delivery');
    expect(body['tax_rate_id'], 3);
    expect(body['track_stock'], false);
    expect(body['barcode'], '2000005123457');
    expect(body.containsKey('id'), isFalse);
  });

  testWidgets('count stock, see what is low, and send a transfer', (
    tester,
  ) async {
    final server = OfficeServer()
      ..on('task/Inventory/overview', (_) => overview)
      ..on('task/Inventory/adjust', (_) => {})
      ..on('task/Inventory/dispatchTransfer', (_) => {});
    await pumpOffice(tester, const StockScreen(), server: server);
    expect(find.text('Stock worth ₹15,000 at cost'), findsOneWidget);
    expect(find.text('4 Bag'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-low')));
    await tester.pumpAndSettle();
    expect(find.text('Groundnut oil 1 L'), findsNothing);
    expect(find.text('Ponni rice 5 kg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-11-1')));
    await tester.pumpAndSettle();
    await tester.enterText(field('adjust-qty'), '7');
    await tester.tap(find.byKey(const Key('adjust-save')));
    await tester.pumpAndSettle();
    expect(server.posts('task/Inventory/adjust').single.body, {
      'product_id': 11,
      'location_id': 1,
      'kind': 'count',
      'quantity': 7,
      'note': '',
    });
    expect(find.text('Stock updated'), findsOneWidget);

    await tester.tap(find.text('Transfers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-send-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send').last);
    await tester.pumpAndSettle();
    expect(server.posts('task/Inventory/dispatchTransfer').single.body, {
      'id': 3,
    });
  });

  testWidgets('move stock from the godown to the shop', (tester) async {
    final server = productServer()
      ..on('task/Inventory/createTransfer', (_) => {'id': 4});
    final places = (overview['locations'] as List).cast<Map<String, dynamic>>();
    await pumpOffice(
      tester,
      TransferFormScreen(locations: places),
      server: server,
    );
    await tester.tap(find.byKey(const Key('transfer-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ponni rice 5 kg'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Inventory/createTransfer').single.body;
    expect(body['from_location_id'], 1);
    expect(body['to_location_id'], 2);
    expect(body['items'], [
      {'product_id': 11, 'quantity': 1, 'batch_no': null, 'expiry_date': null},
    ]);
  });

  testWidgets('thousands of items open fast, and one can be found', (
    tester,
  ) async {
    // 3,000 items in two places. The page used to build all 6,000 rows at
    // once, and again on every tap, which froze phones.
    final rows = [
      for (var i = 0; i < 3000; i++)
        for (final l in [1, 2])
          {
            'product_id': i,
            'name': 'Item $i',
            'sku': 'SKU$i',
            'unit': 'Nos',
            'reorder_level': 5,
            'quantity': i % 9,
            'location_id': l,
            'location_name': l == 1 ? 'Main shop' : 'Back godown',
          },
    ];
    final server = OfficeServer()
      ..on(
        'task/Inventory/overview',
        (_) => {
          ...overview,
          'stock': rows,
          'summary': {'products': 3000, 'low': 1200, 'out': 700, 'value': 0},
        },
      );
    await pumpOffice(tester, const StockScreen(), server: server);
    expect(find.text('3000'), findsOneWidget);
    expect(
      find.byType(ListTile, skipOffstage: false).evaluate().length,
      lessThan(60),
      reason: 'only the rows on screen are built',
    );

    await tester.enterText(find.byKey(const Key('stock-search')), 'item 2999');
    await tester.pumpAndSettle();
    expect(find.text('Item 2999'), findsNWidgets(2));
    expect(find.text('Item 1'), findsNothing);

    await tester.enterText(find.byKey(const Key('stock-search')), 'sku12');
    await tester.pumpAndSettle();
    expect(find.text('Item 12'), findsNWidgets(2));

    await tester.enterText(find.byKey(const Key('stock-search')), 'no such');
    await tester.pumpAndSettle();
    expect(find.text('No item matches that.'), findsOneWidget);
  });

  testWidgets('add a godown', (tester) async {
    final server = OfficeServer()
      ..on('task/Inventory/overview', (_) => overview)
      ..on('task/Inventory/saveLocation', (_) => {});
    await pumpOffice(tester, const LocationsScreen(), server: server);
    expect(find.text('Back godown'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-place')));
    await tester.pumpAndSettle();
    await tester.enterText(field('place-name'), 'Market godown');
    await tester.tap(find.text('Shop').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Godown').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = server.posts('task/Inventory/saveLocation').single.body;
    expect(body['name'], 'Market godown');
    expect(body['type'], 'godown');
    expect(body['is_default'], false);
    expect(body['active'], true);
    expect(body.containsKey('id'), isFalse);
  });
}
