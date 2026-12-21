import 'package:ai_billing/screens/office/products_screen.dart';
import 'package:ai_billing/widgets/form_bits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'office_rig.dart';

/// 130 items, more than one page, named so they sort as listed.
final shopItems = [
  for (var i = 1; i <= 130; i++)
    {
      'id': i,
      'type': 'product',
      'name': 'Item ${i.toString().padLeft(3, '0')}',
      'unit': 'Nos',
      'price': 10 + i,
      'gst_rate': 5,
      'active': 1,
    },
];

List<Call> productCalls(OfficeServer s) =>
    s.calls.where((c) => c.path == 'list/Product').toList();

Finder scrollableOf(String key) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byType(Scrollable),
);

void main() {
  testWidgets('Items and prices shows every item, page by page', (
    tester,
  ) async {
    final server = OfficeServer()..on('list/Product', pagesOf(shopItems));
    await pumpOffice(tester, const ProductsScreen(), server: server);

    final first = productCalls(server).single.query;
    expect(first['limit'], '100');
    expect(first['page'], '1');
    expect(find.text('Item 001'), findsOneWidget);

    // Scrolling to the end brings the rest; the old screen stopped at 200
    // with no way to see more.
    await tester.scrollUntilVisible(
      find.text('Item 130'),
      600,
      scrollable: scrollableOf('product-list'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Item 130'), findsOneWidget);
    expect(productCalls(server).map((c) => c.query['page']), ['1', '2']);
    expect(find.byKey(const Key('load-more')), findsNothing);
  });

  testWidgets('a page that fails waits for Show more, then loads', (
    tester,
  ) async {
    final pages = pagesOf(shopItems);
    var failOnce = true;
    final server = OfficeServer()
      ..on('list/Product', (call) {
        if (call.query['page'] == '2' && failOnce) {
          failOnce = false;
          return 'No signal';
        }
        return pages(call);
      });
    await pumpOffice(tester, const ProductsScreen(), server: server);
    await tester.scrollUntilVisible(
      find.byKey(const Key('load-more')),
      600,
      scrollable: scrollableOf('product-list'),
    );
    await tester.pumpAndSettle();
    expect(find.text('No signal'), findsOneWidget);
    // Scrolling on does not keep asking; the button does.
    await tester.drag(
      find.byKey(const Key('product-list')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(productCalls(server).map((c) => c.query['page']), ['1', '2']);
    expect(find.text('Show more (100 of 130)'), findsOneWidget);

    // The error note sits over the button until it goes.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('No signal'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('load-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('load-more')));
    await tester.pumpAndSettle();
    expect(productCalls(server).map((c) => c.query['page']), ['1', '2', '2']);
    await tester.scrollUntilVisible(
      find.text('Item 130'),
      600,
      scrollable: scrollableOf('product-list'),
    );
    expect(find.text('Item 130'), findsOneWidget);
  });

  testWidgets('a search starts again from the first page', (tester) async {
    final server = OfficeServer()..on('list/Product', pagesOf(shopItems));
    await pumpOffice(tester, const ProductsScreen(), server: server);
    await tester.enterText(find.byType(TextField).first, 'Item 12');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final last = productCalls(server).last.query;
    expect(last['filter.search'], '%Item 12%');
    expect(last['page'], '1');
  });

  testWidgets('the item picker reaches items past the first page', (
    tester,
  ) async {
    final server = OfficeServer()..on('list/Product', pagesOf(shopItems));
    Map<String, dynamic>? picked;
    await pumpOffice(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => picked = await pickProduct(context),
              child: const Text('Pick'),
            ),
          ),
        ),
      ),
      server: server,
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(find.text('Item 001'), findsOneWidget);

    // The picker used to stop at 60 items.
    await tester.scrollUntilVisible(
      find.text('Item 130'),
      600,
      scrollable: scrollableOf('product-picker-list'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item 130'));
    await tester.pumpAndSettle();
    expect(picked?['id'], 130);
  });
}
