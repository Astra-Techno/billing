import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'strings.dart';

/// Error from the billing API, with the server's own message when it sent one.
class ApiException implements Exception {
  ApiException(this.message, {this.status});

  final String message;
  final int? status;

  bool get isUnauthorized => status == 401;
  bool get isNetwork => status == null;

  @override
  String toString() => message;
}

/// Thin client for the existing Slim API. It speaks the same generic
/// routes as the web app: list/all/item/count for reads and task for writes.
class ApiClient {
  ApiClient({required this.baseUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  String baseUrl;
  String? token;
  int? businessId;

  /// Called when the server answers 401, so the app can sign out.
  void Function()? onUnauthorized;

  final http.Client _http;
  static const _timeout = Duration(seconds: 25);

  Uri _uri(String path, [Map<String, dynamic>? params]) {
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final query = <String, String>{};
    params?.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) query[k] = '$v';
    });
    final uri = Uri.parse(base).resolve(path);
    return query.isEmpty ? uri : uri.replace(queryParameters: query);
  }

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
    if (businessId != null) 'X-Business-ID': '$businessId',
  };

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() call,
  ) async {
    http.Response res;
    try {
      res = await call().timeout(_timeout);
    } catch (_) {
      throw ApiException(
        t(
          'No connection to the billing server. Check your internet and try again.',
        ),
      );
    }
    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}
    if (res.statusCode == 401) {
      onUnauthorized?.call();
      throw ApiException(
        body['message']?.toString() ?? t('Please sign in again.'),
        status: 401,
      );
    }
    if (res.statusCode >= 400 || body['success'] == false) {
      throw ApiException(
        body['message']?.toString() ??
            t('Something went wrong ({code}).', {'code': res.statusCode}),
        status: res.statusCode,
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> get(
    String path, [
    Map<String, dynamic>? params,
  ]) => _send(() => _http.get(_uri(path, params), headers: _headers));

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? data,
  ]) => _send(
    () =>
        _http.post(_uri(path), headers: _headers, body: jsonEncode(data ?? {})),
  );

  /// GET list/{name}. Returns the rows and the total count.
  Future<({List<Map<String, dynamic>> rows, int total})> list(
    String name, [
    Map<String, dynamic>? params,
  ]) async {
    final body = await get('list/$name', params);
    return (
      rows: _rows(body['data']),
      total: int.tryParse('${body['total'] ?? 0}') ?? 0,
    );
  }

  Future<List<Map<String, dynamic>>> all(
    String name, [
    Map<String, dynamic>? params,
  ]) async => _rows((await get('all/$name', params))['data']);

  Future<Map<String, dynamic>> item(
    String name, [
    Map<String, dynamic>? params,
  ]) async {
    final data = (await get('item/$name', params))['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is List && data.isNotEmpty && data.first is Map<String, dynamic>) {
      return data.first as Map<String, dynamic>;
    }
    return {};
  }

  /// POST task/{name}/{method}. Returns the `data` part of the answer.
  Future<Map<String, dynamic>> task(
    String name,
    String method, [
    Map<String, dynamic>? data,
  ]) async {
    final body = await post('task/$name/$method', data);
    final d = body['data'];
    return d is Map<String, dynamic> ? d : {};
  }

  /// POST task/{name}/{method} for tasks whose `data` is a list of rows.
  Future<List<Map<String, dynamic>>> taskList(
    String name,
    String method, [
    Map<String, dynamic>? data,
  ]) async => _rows((await post('task/$name/$method', data))['data']);

  /// Downloads a file (e.g. the invoice PDF) with the sign-in headers.
  Future<Uint8List> download(String path) async {
    http.Response res;
    try {
      res = await _http
          .get(_uri(path), headers: _headers)
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiException(
        t('Could not download the file. Check your internet and try again.'),
      );
    }
    if (res.statusCode == 401) {
      onUnauthorized?.call();
      throw ApiException(t('Please sign in again.'), status: 401);
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        t('Could not download the file ({code}).', {'code': res.statusCode}),

        status: res.statusCode,
      );
    }
    return res.bodyBytes;
  }

  static List<Map<String, dynamic>> _rows(dynamic data) =>
      data is List ? data.whereType<Map<String, dynamic>>().toList() : const [];
}
