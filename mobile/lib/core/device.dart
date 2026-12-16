import 'package:flutter/services.dart';

const _channel = MethodChannel('ai_billing/device');

/// The phone's maker and model, e.g. "Samsung SM-A155F", so the shop owner
/// can tell their signed-in devices apart. Falls back to "Android phone".
Future<String> phoneName() async {
  try {
    final raw = await _channel
        .invokeMethod<String>('name')
        .timeout(const Duration(seconds: 2));
    final name = raw?.trim() ?? '';
    return name.isEmpty ? 'Android phone' : name;
  } catch (_) {
    return 'Android phone';
  }
}
