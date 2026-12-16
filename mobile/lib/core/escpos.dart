import 'dart:typed_data';

import 'format.dart';

/// Builds ESC/POS bytes the same way the server's thermal receipt does
/// (InvoiceThermalController::escPos), for the few receipts the phone makes
/// itself: the printer test page and sales saved while offline.
class EscPos {
  EscPos() {
    _bytes.addAll(const [0x1B, 0x40]); // reset
  }

  /// Characters per line on a 58 mm printer with the standard font.
  static const width = 32;
  static const rule = '--------------------------------';

  final _bytes = <int>[];

  /// Adds one line. [align]: 0 left, 1 centre, 2 right.
  void line(String text, {bool bold = false, int align = 0}) {
    _bytes
      ..addAll([0x1B, 0x61, align.clamp(0, 2)])
      ..addAll([0x1B, 0x45, bold ? 1 : 0])
      ..addAll(_ascii(text))
      ..add(0x0A);
  }

  /// "Label ........ value" across the paper width.
  void pair(String label, String value, {bool bold = false}) {
    final gap = width - label.length - value.length;
    line(gap >= 1 ? '$label${' ' * gap}$value' : '$label $value', bold: bold);
  }

  Uint8List done() {
    _bytes.addAll(const [0x1B, 0x45, 0, 0x1B, 0x61, 0, 0x0A, 0x0A]);
    return Uint8List.fromList(_bytes);
  }

  /// Printers speak a code page, not UTF-8: keep plain ASCII, swap the rupee
  /// sign for "Rs" like the server does, and drop control characters.
  static List<int> _ascii(String text) {
    final clean = text
        .replaceAll('₹', 'Rs ')
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');
    final out = <int>[];
    for (final r in clean.runes) {
      out.add(r >= 0x20 && r < 0x7F ? r : 0x3F); // '?'
      if (out.length >= 512) break;
    }
    return out;
  }
}

/// Money for paper: "Rs 1,234.50", Indian grouping like the screens.
String paperMoney(num value) => inr(value).replaceAll('₹', 'Rs ');

/// A short page to check the printer is paired and working.
Uint8List printerTestPage(String shopName) {
  final p = EscPos()
    ..line(shopName.isEmpty ? 'AI Billing' : shopName, bold: true, align: 1)
    ..line('Printer is ready', align: 1)
    ..line(EscPos.rule)
    ..line('Bills from AI Billing will', align: 1)
    ..line('print on this printer.', align: 1)
    ..line(' ');
  return p.done();
}
