import 'package:flutter/foundation.dart';

import 'api.dart';
import 'local_store.dart';
import 'offline.dart';

/// The cashier's shift on this phone: opened with the cash in the drawer,
/// closed with the cash counted. Shifts are optional on the phone; while
/// one is open, every sale carries its id so the server counts it.
class ShiftState extends ChangeNotifier {
  ShiftState(this.store);

  final LocalStore store;

  /// The open shift as the server last sent it, or null.
  Map<String, dynamic>? shift;

  /// False until the server answers `source: phone` (older servers don't).
  bool supported = false;

  String _scope = '';

  int? get id => shift == null ? null : int.tryParse('${shift!['id']}');
  bool get isOpen => id != null;

  String _key(String scope) => 'shift_${scope.hashCode}';

  /// Loads the shift saved on this phone for [scope], so offline sales
  /// made after a restart still carry it.
  Future<void> load(String scope) async {
    _scope = scope;
    final raw = await store.read(_key(scope));
    if (raw is Map && raw['scope'] == scope) {
      shift = raw['shift'] is Map
          ? Map<String, dynamic>.from(raw['shift'] as Map)
          : null;
      supported = raw['supported'] == true;
    } else {
      shift = null;
      supported = false;
    }
    notifyListeners();
  }

  Future<void> _save() => store.write(_key(_scope), {
    'scope': _scope,
    'supported': supported,
    'shift': shift,
  });

  void _take(ApiClient api, Map<String, dynamic> data) {
    _scope = scopeOf(api);
    supported = data['phone'] == true;
    shift = supported && data['shift'] is Map<String, dynamic>
        ? data['shift'] as Map<String, dynamic>
        : null;
  }

  /// Asks the server for this cashier's open phone shift. Leaves the saved
  /// one alone when there is no signal.
  Future<void> refresh(ApiClient api) async {
    try {
      _take(
        api,
        await api.task('CashierShift', 'current', {'source': 'phone'}),
      );
    } on ApiException catch (e) {
      if (e.isNetwork) return;
      if (e.status == 403 || e.status == 404) {
        supported = false;
        shift = null;
      } else {
        rethrow;
      }
    }
    await _save();
    notifyListeners();
  }

  Future<void> open(ApiClient api, double openingCash) async {
    _take(
      api,
      await api.task('CashierShift', 'open', {
        'source': 'phone',
        'opening_cash': openingCash,
      }),
    );
    await _save();
    notifyListeners();
  }

  /// Closes the shift and returns the closed shift (expected, counted and
  /// the difference).
  Future<Map<String, dynamic>> close(
    ApiClient api, {
    required double countedCash,
    String note = '',
  }) async {
    final data = await api.task('CashierShift', 'close', {
      'source': 'phone',
      'counted_cash': countedCash,
      if (note.trim().isNotEmpty) 'closing_note': note.trim(),
    });
    shift = null;
    await _save();
    notifyListeners();
    return data['shift'] is Map<String, dynamic>
        ? data['shift'] as Map<String, dynamic>
        : {};
  }
}
