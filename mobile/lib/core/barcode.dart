import 'package:flutter/widgets.dart';

/// The item whose barcode or SKU is exactly [code], like the web counter's
/// scanner box. Leading zeros matter (EAN-13 vs UPC-A are told apart by the
/// server's own data), so only spaces and case are ignored.
Map<String, dynamic>? findProductByCode(
  Iterable<Map<String, dynamic>> products,
  String code,
) {
  final q = code.trim().toLowerCase();
  if (q.isEmpty) return null;
  for (final field in const ['barcode', 'sku']) {
    for (final p in products) {
      if ('${p[field] ?? ''}'.trim().toLowerCase() == q) return p;
    }
  }
  return null;
}

/// What the scanner shows after a code is read.
class ScanOutcome {
  const ScanOutcome(this.message, {this.added = false});

  final String message;
  final bool added;
}

/// Opens the camera and calls [onCode] for each new code until the shop
/// owner taps Done. Swapped for a fake in tests.
abstract class ScannerPort {
  Future<void> scan(
    BuildContext context,
    ScanOutcome Function(String code) onCode,
  );
}
