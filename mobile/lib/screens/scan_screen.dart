import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/barcode.dart';
import '../theme.dart';
import '../core/strings.dart';

/// The real scanner: the phone camera, through mobile_scanner (ML Kit).
class CameraScanner implements ScannerPort {
  const CameraScanner();

  @override
  Future<void> scan(
    BuildContext context,
    ScanOutcome Function(String code) onCode,
  ) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => ScanScreen(onCode: onCode)));
}

/// Keeps scanning so a whole basket can be rung up without leaving the
/// camera. The same code is ignored for a moment so one packet held still
/// isn't added five times.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.onCode});

  final ScanOutcome Function(String code) onCode;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.itf14,
      BarcodeFormat.qrCode,
    ],
  );

  String? _lastCode;
  DateTime _lastAt = DateTime(2000);
  ScanOutcome? _outcome;
  int _added = 0;

  static const _repeatGap = Duration(milliseconds: 1600);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final code = b.rawValue?.trim();
      if (code == null || code.isEmpty) continue;
      final now = DateTime.now();
      if (code == _lastCode && now.difference(_lastAt) < _repeatGap) return;
      _lastCode = code;
      _lastAt = now;
      final outcome = widget.onCode(code);
      if (outcome.added) {
        HapticFeedback.mediumImpact();
        SystemSound.play(SystemSoundType.click);
      } else {
        HapticFeedback.heavyImpact();
      }
      setState(() {
        _outcome = outcome;
        if (outcome.added) _added++;
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(t('Scan items')),
        actions: [
          IconButton(
            tooltip: t('Torch'),
            onPressed: _controller.toggleTorch,
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _CameraError(error),
            ),
          ),
          // A soft frame to aim with.
          Center(
            child: Container(
              width: 270,
              height: 150,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_outcome != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _outcome!.added
                            ? AppColors.successSoft
                            : AppColors.warnSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _outcome!.added
                                ? Icons.check_circle_rounded
                                : Icons.help_outline_rounded,
                            color: _outcome!.added
                                ? AppColors.success
                                : AppColors.warn,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _outcome!.message,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Text(
                      t('Point the camera at an item barcode'),
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      _added == 0
                          ? t('Done')
                          : plural(
                              _added,
                              'Done · {n} item added',
                              'Done · {n} items added',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError(this.error);

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          denied
              ? t(
                  'AI Billing needs the camera to scan barcodes. Allow Camera for AI Billing in your phone settings, then try again.',
                )
              : t(
                  'The camera could not start. Close other camera apps and try again.',
                ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }
}
