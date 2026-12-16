import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// The live billing server. A different one can be set on the sign-in screen.
const defaultApiUrl = 'https://billing.cloudkart24.com/api';

class Business {
  Business({required this.id, required this.name, this.role});

  final int id;
  final String name;
  final String? role;

  factory Business.fromJson(Map<String, dynamic> j) => Business(
    id: int.tryParse('${j['id']}') ?? 0,
    name: '${j['name'] ?? 'My shop'}',
    role: j['role']?.toString(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

/// Who is signed in, to which shop, and the API client that carries it.
class Session extends ChangeNotifier {
  Session({FlutterSecureStorage? secure, ApiClient? api})
    : _secure = secure ?? const FlutterSecureStorage(),
      api = api ?? ApiClient(baseUrl: defaultApiUrl);

  final FlutterSecureStorage _secure;
  final ApiClient api;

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
    return n.isEmpty ? 'there' : n.split(RegExp(r'\s+')).first;
  }

  static const _kToken = 'auth_token';
  static const _kUrl = 'api_url';
  static const _kBusiness = 'business_id';
  static const _kUser = 'user_name';
  static const _kBusinesses = 'businesses';

  Future<void> restore() async {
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
    });
    final data = body['data'];
    if (data is! Map<String, dynamic> || data['token'] == null) {
      throw ApiException('Sign in did not return a session. Please try again.');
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

  Future<void> _clear() async {
    api.token = null;
    api.businessId = null;
    businesses = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kBusiness);
    await prefs.remove(_kBusinesses);
    await _secure.delete(key: _kToken);
    notifyListeners();
  }
}
