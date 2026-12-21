import 'dart:convert';

import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/reference.dart';
import 'package:ai_billing/core/session.dart';
import 'package:ai_billing/main.dart';
import 'package:ai_billing/theme.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai_billing/core/local_store.dart';

import '../fakes.dart';

/// One call the office screens made.
class Call {
  Call(this.method, this.path, this.query, this.body);
  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, dynamic> body;
}

typedef Answer = Object? Function(Call call);

/// A list answer whose total is the whole list, not just these rows.
class Paged {
  Paged(this.rows, this.total);
  final List<Map<String, dynamic>> rows;
  final int total;
}

/// Answers list calls from [rows] the way the server does: the page asked
/// for by limit and page, with the whole list's total. No limit = all rows.
Answer pagesOf(List<Map<String, dynamic>> rows) => (call) {
  final limit = int.tryParse(call.query['limit'] ?? '') ?? 0;
  if (limit <= 0) return Paged(rows, rows.length);
  final page = int.tryParse(call.query['page'] ?? '') ?? 1;
  return Paged(rows.skip((page - 1) * limit).take(limit).toList(), rows.length);
};

/// A small pretend server for the office screens: answers by path, and
/// keeps every call so a test can check what was sent.
class OfficeServer {
  final calls = <Call>[];
  final routes = <String, Answer>{
    'all/IndianState': (_) => [
      {'id': 33, 'name': 'Tamil Nadu', 'code': '33'},
      {'id': 32, 'name': 'Kerala', 'code': '32'},
    ],
    'all/TaxRate': (_) => [],
  };

  /// Sets what [path] answers. A [String] answer fails with that message.
  void on(String path, Answer answer) => routes[path] = answer;

  List<Call> posts(String path) =>
      calls.where((c) => c.method == 'POST' && c.path == path).toList();

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/', '');
    final body = req.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(req.body) as Map<String, dynamic>;
    final call = Call(req.method, path, req.url.queryParameters, body);
    calls.add(call);
    final route = routes[path];
    if (route == null) {
      return _json({'success': false, 'message': 'No route $path'}, 404);
    }
    final answer = route(call);
    if (answer is String) {
      return _json({'success': false, 'message': answer}, 422);
    }
    if (answer is Paged) {
      return _json({
        'success': true,
        'data': answer.rows,
        'total': answer.total,
      }, 200);
    }
    return _json({
      'success': true,
      'data': answer,
      if (answer is List) 'total': answer.length,
    }, 200);
  }

  http.Response _json(Object body, int status) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

/// Puts [screen] on a phone-sized view, signed in to shop 5.
Future<OfficeServer> pumpOffice(
  WidgetTester tester,
  Widget screen, {
  OfficeServer? server,
  String? role,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  Reference.clear();
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final s = server ?? OfficeServer();
  final api =
      ApiClient(
          baseUrl: 'https://shop.test/api',
          httpClient: MockClient(s.handle),
        )
        ..token = 'tok'
        ..businessId = 5;
  final session = Session(
    api: api,
    store: MemoryStore(),
    printerPort: FakePrinterPort(),
  );
  if (role != null) {
    session.businesses = [Business(id: 5, name: 'Shop', role: role)];
  }
  await tester.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp(theme: buildTheme(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
  return s;
}
