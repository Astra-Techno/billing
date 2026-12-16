import 'dart:typed_data';

import 'package:ai_billing/core/barcode.dart';
import 'package:ai_billing/core/printer.dart';
import 'package:material_ui/material_ui.dart';

/// A pretend Bluetooth stack with one paired printer.
class FakePrinterPort implements PrinterPort {
  FakePrinterPort({List<PrinterDevice>? devices})
    : devices =
          devices ??
          [const PrinterDevice(name: 'PSF588', address: '66:22:B3:01:02:03')];

  final List<PrinterDevice> devices;
  final sent = <(String, Uint8List)>[];
  PrinterException? failWith;
  int settingsOpened = 0;

  @override
  Future<List<PrinterDevice>> pairedPrinters() async {
    if (failWith != null) throw failWith!;
    return devices;
  }

  @override
  Future<void> send(String address, Uint8List bytes) async {
    if (failWith != null) throw failWith!;
    sent.add((address, bytes));
  }

  @override
  Future<void> openBluetoothSettings() async => settingsOpened++;
}

/// "Scans" a fixed list of codes, one after another.
class FakeScanner implements ScannerPort {
  FakeScanner(this.codes);

  final List<String> codes;
  final outcomes = <ScanOutcome>[];

  @override
  Future<void> scan(
    BuildContext context,
    ScanOutcome Function(String code) onCode,
  ) async {
    for (final c in codes) {
      outcomes.add(onCode(c));
    }
  }
}
