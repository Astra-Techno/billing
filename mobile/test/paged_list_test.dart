import 'dart:async';

import 'package:ai_billing/core/paged_list.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> items(int n) => [
  for (var i = 1; i <= n; i++) {'id': i, 'name': 'Item $i'},
];

/// A pretend server that pages through [rows] and keeps every page asked for.
class Pages {
  Pages(this.rows);
  List<Map<String, dynamic>> rows;
  final asked = <int>[];

  Future<ListPage> call(int page, int limit) async {
    asked.add(page);
    return (
      rows: rows.skip((page - 1) * limit).take(limit).toList(),
      total: rows.length,
    );
  }
}

void main() {
  test('reads past the first page until every item is in', () async {
    final server = Pages(items(250));
    final list = PagedRows(server.call, pageSize: 100);
    expect(await list.reset(), isTrue);
    expect(list.rows, hasLength(100));
    expect(list.total, 250);
    expect(list.hasMore, isTrue);

    expect(await list.more(), isTrue);
    expect(await list.more(), isTrue);
    expect(list.rows, hasLength(250));
    expect(list.rows.last['name'], 'Item 250');
    expect(list.hasMore, isFalse);
    expect(await list.more(), isFalse);
    expect(server.asked, [1, 2, 3]);
  });

  test('a short list is complete after one page', () async {
    final server = Pages(items(12));
    final list = PagedRows(server.call, pageSize: 100);
    await list.reset();
    expect(list.rows, hasLength(12));
    expect(list.hasMore, isFalse);
  });

  test('a short page ends the list even when the total says more', () async {
    final list = PagedRows(
      (page, limit) async => (rows: items(40), total: 9999),
      pageSize: 100,
    );
    await list.reset();
    expect(list.hasMore, isFalse);
  });

  test('an item that shifts into the next page is kept once', () async {
    final server = Pages(items(150));
    final list = PagedRows(server.call, pageSize: 100);
    await list.reset();
    // A new item lands inside page 1 on the server, so item 100 slides
    // onto page 2 and would show twice.
    server.rows = [
      ...items(99),
      {'id': 9000, 'name': 'A new item'},
      ...items(150).skip(99),
    ];
    await list.more();
    final ids = list.rows.map((r) => r['id']).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids.last, 150);
  });

  test('a page for an old search is dropped', () async {
    final slow = Completer<ListPage>();
    var calls = 0;
    final list = PagedRows((page, limit) {
      calls++;
      if (calls == 1) return slow.future;
      return Future.value((rows: [{'id': 7, 'name': 'Sugar'}], total: 1));
    }, pageSize: 100);
    final first = list.reset();
    expect(await list.reset(), isTrue);
    slow.complete((rows: items(100), total: 300));
    expect(await first, isFalse);
    expect(list.rows.single['name'], 'Sugar');
    expect(list.hasMore, isFalse);
  });

  test('a failed page is asked for again next time', () async {
    final server = Pages(items(150));
    var fail = true;
    final list = PagedRows((page, limit) {
      if (page == 2 && fail) {
        fail = false;
        throw Exception('No signal');
      }
      return server.call(page, limit);
    }, pageSize: 100);
    await list.reset();
    await expectLater(list.more(), throwsException);
    expect(list.loadingMore, isFalse);
    expect(await list.more(), isTrue);
    expect(list.rows, hasLength(150));
    expect(server.asked, [1, 2]);
  });
}
