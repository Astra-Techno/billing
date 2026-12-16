import 'dart:convert';

import 'package:ai_billing/core/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sends the token and shop on every call and reads list rows', () async {
    late http.Request seen;
    final api =
        ApiClient(
            baseUrl: 'https://shop.test/api',
            httpClient: MockClient((req) async {
              seen = req;
              return http.Response(
                jsonEncode({
                  'success': true,
                  'data': [
                    {'id': 1},
                    {'id': 2},
                  ],
                  'total': 7,
                }),
                200,
              );
            }),
          )
          ..token = 'abc'
          ..businessId = 9;
    final res = await api.list('Invoice', {
      'filter.status': 'paid',
      'filter.search': null,
      'limit': 30,
    });
    expect(res.rows.length, 2);
    expect(res.total, 7);
    expect(
      seen.url.toString(),
      'https://shop.test/api/list/Invoice?filter.status=paid&limit=30',
    );
    expect(seen.headers['Authorization'], 'Bearer abc');
    expect(seen.headers['X-Business-ID'], '9');
  });

  test('posts tasks as JSON and returns the data part', () async {
    late http.Request seen;
    final api = ApiClient(
      baseUrl: 'https://shop.test/api/',
      httpClient: MockClient((req) async {
        seen = req;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'invoice_id': 41, 'number': 'INV-41'},
          }),
          200,
        );
      }),
    );
    final data = await api.task('Invoice', 'checkout', {
      'pos_request_id': 'x',
      'method': 'cash',
    });
    expect(seen.method, 'POST');
    expect(seen.url.path, '/api/task/Invoice/checkout');
    expect(jsonDecode(seen.body)['method'], 'cash');
    expect(data['number'], 'INV-41');
  });

  test('passes on the server message and signs out on 401', () async {
    var signedOut = false;
    final api = ApiClient(
      baseUrl: 'https://shop.test/api',
      httpClient: MockClient(
        (req) async => req.url.path.endsWith('/bad')
            ? http.Response(
                jsonEncode({
                  'success': false,
                  'message': 'Amount is too high.',
                }),
                422,
              )
            : http.Response(
                jsonEncode({'success': false, 'message': 'Session expired'}),
                401,
              ),
      ),
    )..onUnauthorized = () => signedOut = true;

    await expectLater(
      api.post('bad'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Amount is too high.',
        ),
      ),
    );
    expect(signedOut, isFalse);
    await expectLater(
      api.get('list/Invoice'),
      throwsA(isA<ApiException>().having((e) => e.isUnauthorized, '401', true)),
    );
    expect(signedOut, isTrue);
  });

  test('marks a dropped connection as a network error', () async {
    final api = ApiClient(
      baseUrl: 'https://shop.test/api',
      httpClient: MockClient(
        (_) async => throw http.ClientException('offline'),
      ),
    );
    await expectLater(
      api.task('Invoice', 'checkout'),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', true)),
    );
  });
}
