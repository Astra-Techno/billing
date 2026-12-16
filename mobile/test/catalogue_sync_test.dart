import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/catalogue_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer();
    api = ApiClient(
      baseUrl: 'https://shop.test/api',
      httpClient: MockClient(server.handle),
    )..token = 'tok';
  });

  List<String> names(CatalogueSync s) => [
    for (final p in s.products) '${p['name']}',
  ];

  test('first sync fetches every item and keeps the server time', () async {
    final s = await syncCatalogue(api);
    expect(s.full, isTrue);
    expect(names(s), ['Ponni rice 5 kg', 'Groundnut oil 1 L']);
    expect(s.cursor, '2026-12-16 10:00:00');
    expect(server.sinces, [null]);
  });

  test('a later sync merges only what changed', () async {
    final first = await syncCatalogue(api);
    server.serverTime = '2026-12-16 12:00:00';
    server.changedSince.addAll([
      {'id': 12, 'name': 'Groundnut oil 1 L', 'price': 230, 'active': 1},
      {'id': 11, 'name': 'Ponni rice 5 kg', 'price': 420, 'active': 0},
      {'id': 13, 'name': 'Atta 1 kg', 'price': 60, 'active': 1},
    ]);
    final s = await syncCatalogue(
      api,
      cached: first.products,
      since: first.cursor,
    );
    expect(s.full, isFalse);
    expect(s.changed, 3);
    expect(names(s), ['Atta 1 kg', 'Groundnut oil 1 L']);
    expect(s.products.last['price'], 230);
    expect(s.cursor, '2026-12-16 12:00:00');
    expect(server.sinces.last, '2026-12-16 10:00:00');
  });

  test('nothing changed keeps the items and the old cursor', () async {
    final first = await syncCatalogue(api);
    final s = await syncCatalogue(
      api,
      cached: first.products,
      since: first.cursor,
    );
    expect(s.changed, 0);
    expect(names(s), unorderedEquals(names(first)));
    expect(s.cursor, first.cursor);
  });

  test('a large shop comes in pages of 500', () async {
    server.products
      ..clear()
      ..addAll([
        for (var i = 1; i <= 1201; i++)
          {
            'id': i,
            'name': 'Item ${i.toString().padLeft(4, '0')}',
            'active': 1,
          },
      ]);
    final s = await syncCatalogue(api);
    expect(s.products.length, 1201);
    expect(server.sinces.length, 3);
    final pages = [
      for (final r in server.calls)
        if (r.url.path.endsWith('Product:changes'))
          r.url.queryParameters['page'],
    ];
    expect(pages, ['1', '2', '3']);
  });

  test('an older server falls back to the whole list', () async {
    server.oldServer = true;
    server.products.add({'id': 14, 'name': 'Old soap', 'active': 0});
    final s = await syncCatalogue(api, cached: const [], since: 'x');
    expect(s.full, isTrue);
    expect(s.cursor, isNull);
    expect(names(s), ['Ponni rice 5 kg', 'Groundnut oil 1 L']);
    expect(server.calls.map((r) => r.url.path.replaceFirst('/api/', '')), [
      'list/Product:changes',
      'all/Product',
    ]);
  });
}
