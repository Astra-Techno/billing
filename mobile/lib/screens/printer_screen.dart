import 'package:material_ui/material_ui.dart';

import '../core/escpos.dart';
import '../core/printer.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';

/// Pick the Bluetooth printer, print a test page, and choose whether every
/// sale prints by itself.
class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});

  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  List<PrinterDevice> _devices = [];
  bool _loading = true;
  bool _testing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final printer = SessionScope.read(context).printer;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await printer.port.pairedPrinters();
      if (!mounted) return;
      setState(() {
        _devices = list;
        _loading = false;
      });
    } on PrinterException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _test() async {
    final session = SessionScope.read(context);
    setState(() => _testing = true);
    try {
      await session.printer.printBytes(
        printerTestPage(session.business?.name ?? ''),
      );
      if (mounted) showMessage(context, t('Test page sent'));
    } on PrinterException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final printer = SessionScope.of(context).printer;
    return ListenableBuilder(
      listenable: printer,
      builder: (context, _) {
        final chosen = printer.printer?.address;
        return Scaffold(
          appBar: AppBar(
            title: Text(t('Bluetooth printer')),
            actions: [
              IconButton(
                tooltip: t('Look again'),
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                t(
                  'Turn the printer on and pair it once in your phone\'s Bluetooth '
                  'settings (the PIN is usually 0000 or 1234). Then pick it here.',
                ),
                style: TextStyle(color: AppColors.muted, fontSize: 15),
              ),
              const SizedBox(height: 14),
              Card(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _error != null
                    ? _Problem(
                        _error!,
                        onRetry: _load,
                        onSettings: printer.port.openBluetoothSettings,
                      )
                    : _devices.isEmpty
                    ? _Problem(
                        t(
                          'No paired printers yet. Pair your printer in Bluetooth settings, then tap Look again.',
                        ),
                        onRetry: _load,
                        onSettings: printer.port.openBluetoothSettings,
                      )
                    : RadioGroup<String>(
                        groupValue: chosen,
                        onChanged: (address) => printer.choose(
                          _devices.firstWhere((d) => d.address == address),
                        ),
                        child: Column(
                          children: [
                            for (final d in _devices)
                              RadioListTile<String>(
                                value: d.address,
                                title: Text(
                                  d.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  d.address,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                  ),
                                ),
                                secondary: const Icon(
                                  Icons.print_outlined,
                                  color: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
              if (printer.printer != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile(
                    value: printer.autoPrint,
                    onChanged: printer.setAutoPrint,
                    title: Text(
                      t('Print every sale'),
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      t('The bill prints as soon as the sale is complete'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.receipt_outlined),
                  label: Text(t('Print a test page')),
                ),
                TextButton(
                  onPressed: () => printer.choose(null),
                  child: Text(t('Stop using this printer')),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                t(
                  'Works with 58 mm Bluetooth receipt printers such as the PSF588 and SC588.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.text, {required this.onRetry, required this.onSettings});

  final String text;
  final VoidCallback onRetry;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        const Icon(
          Icons.bluetooth_disabled_rounded,
          size: 40,
          color: AppColors.muted,
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onSettings,
                child: Text(t('Settings')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: onRetry,
                child: Text(t('Look again')),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
