import 'dart:convert';

import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/barcode.dart';
import 'package:ai_billing/core/escpos.dart';
import 'package:ai_billing/core/format.dart';
import 'package:ai_billing/core/local_store.dart';
import 'package:ai_billing/core/offline.dart';
import 'package:ai_billing/core/printer.dart';
import 'package:ai_billing/screens/devices_screen.dart';
import 'package:ai_billing/screens/shift_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

QueuedBill bill(String id, {String scope = 'https://shop.test/api|5'}) =>
    QueuedBill(
      id: id,
      scope: scope,
      body: {
        'pos_request_id': id,
        'issue_date': '2026-12-14',
        'due_date': '2026-12-14',
        'payment_date': '2026-12-14',
        'method': 'cash',
        'items': [
          {'product_id': 11, 'quantity': 2, 'unit_price': 400, 'gst_rate': 5},
        ],
      },
      total: 840,
      customer: 'Walk-in customer',
      lines: [
        {'name': 'Ponni rice 5 kg', 'qty': 2, 'unit': 'Bag', 'amount': 840},
      ],
      createdAt: DateTime(2026, 12, 14, 18, 5),
    );

ApiClient apiWith(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(baseUrl: 'https://shop.test/api', httpClient: MockClient(handler))
      ..token = 'tok'
      ..businessId = 5;

http.Response ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

const id1 = '0f8c2a4e-1111-4c1e-9a43-6a1d2b3c4d5e';
const id2 = '0f8c2a4e-2222-4c1e-9a43-6a1d2b3c4d5e';

void main() {
  group('ESC/POS', () {
    test('resets, aligns, bolds and ends like the server receipt', () {
      final p = EscPos()..line('Hi', bold: true, align: 1);
      final bytes = p.done();
      expect(bytes.sublist(0, 2), [0x1B, 0x40]);
      expect(bytes.sublist(2, 11), [
        0x1B, 0x61, 1, 0x1B, 0x45, 1, 0x48, 0x69, 0x0A, //
      ]);
      expect(bytes.sublist(bytes.length - 8), [
        0x1B, 0x45, 0, 0x1B, 0x61, 0, 0x0A, 0x0A, //
      ]);
    });

    test('keeps paper text plain ASCII', () {
      final bytes = (EscPos()..line('₹50 சாதம்')).done();
      final text = ascii.decode(bytes.sublist(8, bytes.length - 9));
      expect(text, startsWith('Rs 50 '));
      expect(text.contains('?'), isTrue);
      expect(bytes.every((b) => b < 0x80), isTrue);
    });

    test('pairs fill the 32-column line', () {
      final bytes = (EscPos()..pair('TOTAL', 'Rs 840')).done();
      final text = ascii.decode(bytes.sublist(8, 8 + 32));
      expect(text, 'TOTAL${' ' * 21}Rs 840');
    });

    test('offline receipt says the bill number is pending', () {
      final text = latin1.decode(
        pendingReceipt(bill(id1), shopName: 'Sri Murugan Stores'),
      );
      expect(text, contains('Sri Murugan Stores'));
      expect(text, contains('pending'));
      expect(text, contains('Ponni rice 5 kg'));
      expect(text, contains('Rs 840'));
      expect(text, contains('Paid by CASH'));
    });
  });

  group('barcode lookup', () {
    final products = [
      {'id': 1, 'name': 'Rice', 'barcode': '8901234567890', 'sku': 'RICE5'},
      {'id': 2, 'name': 'Oil', 'barcode': '', 'sku': '8901234567890-B'},
      {'id': 3, 'name': 'Salt', 'sku': 'salt1'},
    ];
    test('matches the barcode exactly, then the SKU', () {
      expect(findProductByCode(products, '8901234567890')?['id'], 1);
      expect(findProductByCode(products, ' SALT1 ')?['id'], 3);
      expect(findProductByCode(products, '890123456789'), isNull);
      expect(findProductByCode(products, '  '), isNull);
    });
  });

  group('offline queue', () {
    test('keeps sales across app restarts and ignores a double save', () async {
      final store = MemoryStore();
      final q = OfflineQueue(store)..useScope('https://shop.test/api|5');
      await q.add(bill(id1));
      await q.add(bill(id1));
      final again = OfflineQueue(store)..useScope('https://shop.test/api|5');
      await again.load();
      expect(again.bills.map((b) => b.id), [id1]);
      expect(again.total, 840);
    });

    test(
      'sends each sale once with its own id and date, oldest first',
      () async {
        final sent = <Map<String, dynamic>>[];
        final api = apiWith((req) async {
          sent.add(jsonDecode(req.body) as Map<String, dynamic>);
          return ok({
            'invoice_id': 70 + sent.length,
            'number': 'INV-${sent.length}',
          });
        });
        final q = OfflineQueue(MemoryStore());
        await q.add(bill(id1));
        await q.add(bill(id2));
        await q.add(bill('other', scope: 'https://shop.test/api|9'));
        final r = await q.sync(api);
        expect(r.sent, 2);
        expect(sent.map((b) => b['pos_request_id']), [id1, id2]);
        expect(sent.first['issue_date'], '2026-12-14');
        expect(sent.first['payment_date'], '2026-12-14');
        expect(q.bills, isEmpty);
        // Another shop's sale waits for that shop.
        q.useScope('https://shop.test/api|9');
        expect(q.bills.length, 1);
      },
    );

    test('a dropped connection keeps everything for later', () async {
      final api = apiWith((_) async => throw http.ClientException('offline'));
      final q = OfflineQueue(MemoryStore());
      await q.add(bill(id1));
      final r = await q.sync(api);
      expect(r.offline, isTrue);
      expect(q.waitingCount, 1);
      expect(q.bills.single.failed, isFalse);
    });

    test('a sale the server turns down is marked and kept', () async {
      var reject = true;
      var calls = 0;
      final api = apiWith((_) async {
        calls++;
        return reject
            ? http.Response(
                jsonEncode({'success': false, 'message': 'Product not found.'}),
                422,
              )
            : ok({'invoice_id': 9});
      });
      final q = OfflineQueue(MemoryStore());
      await q.add(bill(id1));
      await q.add(bill(id2));
      final r = await q.sync(api);
      expect(r.failed, 2);
      expect(q.bills.first.error, 'Product not found.');
      // Not retried on its own...
      await q.sync(api);
      expect(calls, 2);
      // ...but the owner can try again.
      reject = false;
      final again = await q.sync(api, retryFailed: true);
      expect(again.sent, 2);
      expect(q.bills, isEmpty);
    });

    test('a server error stops and keeps the sale waiting', () async {
      final api = apiWith(
        (_) async => http.Response(jsonEncode({'success': false}), 503),
      );
      final q = OfflineQueue(MemoryStore());
      await q.add(bill(id1));
      final r = await q.sync(api);
      expect(r.offline, isTrue);
      expect(q.bills.single.failed, isFalse);
    });
  });

  group('offline cache', () {
    test('keeps items per shop with only the fields billing needs', () async {
      final cache = OfflineCache(MemoryStore());
      await cache.saveCatalogue('a|5', [
        {'id': 1, 'name': 'Rice', 'price': 420, 'cost_price': 300},
      ], 3);
      final saved = await cache.loadCatalogue('a|5');
      expect(saved!.products.single, {'id': 1, 'name': 'Rice', 'price': 420});
      expect(saved.locationId, 3);
      expect(await cache.loadCatalogue('a|6'), isNull);
      await cache.saveShop('a|5', name: 'Shop', upiId: 'shop@bank');
      expect((await cache.loadShop('a|5'))!.upiId, 'shop@bank');
    });
  });

  group('printer', () {
    test('prints the server receipt on the chosen printer', () async {
      final port = FakePrinterPort();
      final store = MemoryStore();
      final printer = PrinterSettings(port: port, store: store);
      await printer.choose(port.devices.first);
      await printer.setAutoPrint(true);
      final api = apiWith((req) async {
        expect(req.url.path, '/api/invoice/77/serial-data');
        return ok({
          'bytes': base64Encode([0x1B, 0x40, 0x41]),
        });
      });
      await printer.printInvoice(api, 77);
      expect(port.sent.single.$1, '66:22:B3:01:02:03');
      expect(port.sent.single.$2, [0x1B, 0x40, 0x41]);

      final reloaded = PrinterSettings(port: port, store: store);
      await reloaded.load();
      expect(reloaded.printer?.name, 'PSF588');
      expect(reloaded.autoPrint, isTrue);
      await reloaded.choose(null);
      expect(reloaded.autoPrint, isFalse);
    });

    test('asks for a printer before printing', () async {
      final printer = PrinterSettings(
        port: FakePrinterPort(),
        store: MemoryStore(),
      );
      await expectLater(
        printer.printBytes(printerTestPage('Shop')),
        throwsA(isA<PrinterException>()),
      );
    });
  });

  test('says when items were saved', () {
    final now = DateTime(2026, 12, 16, 18);
    expect(savedWhen(DateTime(2026, 12, 16, 16, 10), now), 'at 4:10 PM');
    expect(savedWhen(DateTime(2026, 12, 15, 9, 5), now), 'on 15 Dec, 9:05 AM');
  });

  test('device labels and last used days', () {
    final now = DateTime(2026, 12, 16, 15);
    expect(deviceLabel('web'), 'Web browser');
    expect(deviceLabel(null), 'Web browser');
    expect(deviceLabel('Redmi Note 13'), 'Redmi Note 13');
    expect(lastUsed('2026-12-16 09:00:00', now), 'Used today');
    expect(lastUsed('2026-12-15 23:59:00', now), 'Used yesterday');
    expect(lastUsed('2026-11-20 18:30:00', now), 'Used 20 Nov');
    expect(lastUsed('2025-11-20 18:30:00', now), 'Used 20 Nov 2025');
    expect(lastUsed(null, now), 'Not used yet');
  });

  test('shift wording', () {
    expect(differenceText(0), 'Cash matches');
    expect(differenceText(-10), 'Short by ₹10');
    expect(differenceText(25.5), 'Over by ₹25.50');
    final now = DateTime(2026, 12, 16, 15);
    expect(openedWhen('2026-12-16 09:30:00', now), '9:30 AM');
    expect(openedWhen('2026-12-15 21:05:00', now), '15 Dec, 9:05 PM');
  });
}
