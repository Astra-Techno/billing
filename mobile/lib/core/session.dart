import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'barcode.dart';
import 'device.dart';
import 'local_store.dart';
import 'offline.dart';
import 'printer.dart';
import 'shift.dart';
import 'strings.dart';

/// The live billing server. A different one can be set on the sign-in screen.
const defaultApiUrl = 'https://billing.cloudkart24.com/api';

class Business {
  Business({required this.id, required this.name, this.role});

  final int id;
  final String name;
  final String? role;

  factory Business.fromJson(Map<String, dynamic> j) => Business(
    id: int.tryParse('${j['id']}') ?? 0,
    name: '${j['name'] ?? t('My shop')}',
    role: j['role']?.toString(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

/// Who is signed in, to which shop, and the API client that carries it.
class Session extends ChangeNotifier {
  Session({
    FlutterSecureStorage? secure,
    ApiClient? api,
    LocalStore? store,
    PrinterPort? printerPort,
    this.scanner,
  }) : _secure = secure ?? const FlutterSecureStorage(),
       api = api ?? ApiClient(baseUrl: defaultApiUrl),
       store = store ?? FileStore() {
    offline = OfflineQueue(this.store);
    cache = OfflineCache(this.store);
    printer = PrinterSettings(
      port: printerPort ?? AndroidBluetoothPrinter(),
      store: this.store,
    );
    shift = ShiftState(this.store);
  }

  final FlutterSecureStorage _secure;
  final ApiClient api;

  /// Phone-side storage for offline billing and printer choice.
  final LocalStore store;

  /// Sales made with no signal, waiting to be sent.
  late final OfflineQueue offline;

  /// Items and shop details for billing with no signal.
  late final OfflineCache cache;

  /// The paired Bluetooth printer.
  late final PrinterSettings printer;

  /// The cashier's open shift on this phone, if any.
  late final ShiftState shift;

  /// The camera scanner; null means the real one.
  final ScannerPort? scanner;

  /// True once the server answered `Dashboard:today`, which came with the
  /// `filter.unpaid` bill filter. Older servers ignore that filter, so the
  /// phone only uses it when this is true.
  final dayTotals = ValueNotifier<bool>(false);

  bool ready = false;
  String userName = '';
  List<Business> businesses = [];

  bool get signedIn => api.token != null;
  bool get needsBusiness => signedIn && api.businessId == null;
  Business? get business {
    for (final b in businesses) {
      if (b.id == api.businessId) return b;
    }
    return null;
  }

  String get firstName {
    final n = userName.trim();
    return n.isEmpty ? '' : n.split(RegExp(r'\s+')).first;
  }

  static const _kToken = 'auth_token';
  static const _kUrl = 'api_url';
  static const _kBusiness = 'business_id';
  static const _kUser = 'user_name';
  static const _kBusinesses = 'businesses';

  Future<void> restore() async {
    await loadLanguage();
    final prefs = await SharedPreferences.getInstance();

    api.baseUrl = prefs.getString(_kUrl) ?? defaultApiUrl;
    api.token = await _secure.read(key: _kToken);
    api.businessId = prefs.getInt(_kBusiness);
    userName = prefs.getString(_kUser) ?? '';
    final raw = prefs.getString(_kBusinesses);
    if (raw != null) {
      try {
        businesses = (jsonDecode(raw) as List)
            .whereType<Map<String, dynamic>>()
            .map(Business.fromJson)
            .toList();
      } catch (_) {}
    }
    api.onUnauthorized = () => _clear();
    try {
      await offline.load().timeout(const Duration(seconds: 5));
      await printer.load().timeout(const Duration(seconds: 5));
      await shift.load(scopeOf(api)).timeout(const Duration(seconds: 5));
    } catch (_) {}
    offline.useScope(scopeOf(api));
    ready = true;
    notifyListeners();
  }

  Future<void> signIn({
    required String url,
    required String email,
    required String password,
  }) async {
    api.baseUrl = url.trim().isEmpty ? defaultApiUrl : url.trim();
    api.token = null;
    api.businessId = null;
    final body = await api.post('login', {
      'email': email.trim(),
      'password': password,
      'device_name': await phoneName(),
    });
    final data = body['data'];
    if (data is! Map<String, dynamic> || data['token'] == null) {
      throw ApiException(
        t('Sign in did not return a session. Please try again.'),
      );
    }
    final user = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : const {};
    userName = '${user['name'] ?? ''}';
    businesses =
        (data['businesses'] is List ? data['businesses'] as List : const [])
            .whereType<Map<String, dynamic>>()
            .map(Business.fromJson)
            .toList();
    api.token = '${data['token']}';
    api.businessId = int.tryParse('${data['business_id'] ?? ''}');
    offline.useScope(scopeOf(api));
    await shift
        .load(scopeOf(api))
        .timeout(const Duration(seconds: 5))
        .catchError((_) {});
    await _save();
    notifyListeners();
  }

  Future<void> chooseBusiness(int id) async {
    final data = await api.post('switch-business', {'business_id': id});
    final d = data['data'];
    if (d is Map<String, dynamic> && d['token'] != null) {
      api.token = '${d['token']}';
    }
    api.businessId = id;
    offline.useScope(scopeOf(api));
    await shift
        .load(scopeOf(api))
        .timeout(const Duration(seconds: 5))
        .catchError((_) {});
    await _save();
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await api.post('logout');
    } catch (_) {}
    await _clear();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUrl, api.baseUrl);
    await prefs.setString(_kUser, userName);
    await prefs.setString(
      _kBusinesses,
      jsonEncode(businesses.map((b) => b.toJson()).toList()),
    );
    if (api.businessId != null) {
      await prefs.setInt(_kBusiness, api.businessId!);
    } else {
      await prefs.remove(_kBusiness);
    }
    if (api.token != null) await _secure.write(key: _kToken, value: api.token);
  }

  /// Sales saved offline are kept on sign-out: they belong to the shop and
  /// send the next time anyone signs in to it on this phone.
  Future<void> _clear() async {
    api.token = null;
    api.businessId = null;
    offline.useScope(scopeOf(api));
    businesses = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kBusiness);
    await prefs.remove(_kBusinesses);
    await _secure.delete(key: _kToken);
    notifyListeners();
  }
}
