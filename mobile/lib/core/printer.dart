import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'local_store.dart';
import 'strings.dart';

class PrinterDevice {
  const PrinterDevice({required this.name, required this.address});

  final String name;
  final String address;

  factory PrinterDevice.fromJson(Map<String, dynamic> j) => PrinterDevice(
    name: '${j['name'] ?? ''}'.trim().isEmpty
        ? 'Bluetooth printer'
        : '${j['name']}',
    address: '${j['address'] ?? ''}',
  );

  Map<String, dynamic> toJson() => {'name': name, 'address': address};
}

/// Why printing failed, in words a shop owner can act on.
class PrinterException implements Exception {
  PrinterException(this.code, this.message);

  /// off, permission, unsupported, connect, write, or other.
  final String code;
  final String message;

  @override
  String toString() => message;

  static PrinterException fromPlatform(PlatformException e) => PrinterException(
    e.code,
    switch (e.code) {
      'off' => t('Bluetooth is off. Turn it on and try again.'),
      'permission' => t(
        'AI Billing needs the Nearby devices permission to reach the printer.',
      ),
      'unsupported' => t('This phone has no Bluetooth.'),
      'connect' => t(
        'Could not reach the printer. Check it is on, charged and near the phone.',
      ),
      'write' => t('The printer stopped before the bill finished printing.'),
      _ => e.message ?? t('The printer did not respond.'),
    },
  );
}

/// The phone's Bluetooth, as the app needs it: printers already paired in
/// Android settings, and sending bytes to one of them.
abstract class PrinterPort {
  Future<List<PrinterDevice>> pairedPrinters();
  Future<void> send(String address, Uint8List bytes);
  Future<void> openBluetoothSettings();
}

/// Talks to the small Kotlin channel in MainActivity (classic Bluetooth SPP,
/// which 58 mm printers such as the PSF588/SC588 use).
class AndroidBluetoothPrinter implements PrinterPort {
  static const _channel = MethodChannel('ai_billing/bluetooth_printer');

  @override
  Future<List<PrinterDevice>> pairedPrinters() async {
    try {
      final list = await _channel.invokeListMethod<Object?>('paired') ?? [];
      return list
          .whereType<Map>()
          .map((m) => PrinterDevice.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on PlatformException catch (e) {
      throw PrinterException.fromPlatform(e);
    } on MissingPluginException {
      throw PrinterException(
        'unsupported',
        t('Printing works on Android phones.'),
      );
    }
  }

  @override
  Future<void> send(String address, Uint8List bytes) async {
    try {
      await _channel.invokeMethod<void>('print', {
        'address': address,
        'bytes': bytes,
      });
    } on PlatformException catch (e) {
      throw PrinterException.fromPlatform(e);
    } on MissingPluginException {
      throw PrinterException(
        'unsupported',
        t('Printing works on Android phones.'),
      );
    }
  }

  @override
  Future<void> openBluetoothSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {}
  }
}

/// The chosen printer and whether to print every sale, kept on the phone.
class PrinterSettings extends ChangeNotifier {
  PrinterSettings({required this.port, required this.store});

  final PrinterPort port;
  final LocalStore store;

  static const _key = 'printer';

  PrinterDevice? printer;
  bool autoPrint = false;

  Future<void> load() async {
    final raw = await store.read(_key);
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      if (m['address'] is String && '${m['address']}'.isNotEmpty) {
        printer = PrinterDevice.fromJson(m);
      }
      autoPrint = m['auto_print'] == true;
    }
    notifyListeners();
  }

  Future<void> _save() =>
      store.write(_key, {...?printer?.toJson(), 'auto_print': autoPrint});

  Future<void> choose(PrinterDevice? device) async {
    printer = device;
    if (device == null) autoPrint = false;
    await _save();
    notifyListeners();
  }

  Future<void> setAutoPrint(bool value) async {
    autoPrint = value && printer != null;
    await _save();
    notifyListeners();
  }

  /// Sends ready-made bytes to the chosen printer.
  Future<void> printBytes(Uint8List bytes) async {
    final p = printer;
    if (p == null) {
      throw PrinterException(
        'none',
        t('Choose your Bluetooth printer in More > Bluetooth printer first.'),
      );
    }
    await port.send(p.address, bytes);
  }

  /// Prints a saved bill: the server builds the receipt (shop header, GST
  /// lines, UPI) as ESC/POS bytes, and the phone only forwards them.
  Future<void> printInvoice(ApiClient api, int invoiceId) async {
    if (printer == null) {
      throw PrinterException(
        'none',
        t('Choose your Bluetooth printer in More > Bluetooth printer first.'),
      );
    }
    final body = await api.get('invoice/$invoiceId/serial-data');
    final data = body['data'];
    final b64 = data is Map ? data['bytes'] : null;
    if (b64 is! String || b64.isEmpty) {
      throw PrinterException('other', t('The server sent an empty receipt.'));
    }
    await printBytes(base64Decode(b64));
  }
}
