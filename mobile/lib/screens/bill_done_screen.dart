import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../core/printer.dart';
import '../core/share_bill.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'bill_detail_screen.dart';
import 'printer_screen.dart';
import '../core/strings.dart';

/// Shown after a sale. Pops true for Next bill, false for Done.
class BillDoneScreen extends StatefulWidget {
  const BillDoneScreen({
    super.key,
    required this.invoiceId,
    required this.number,
    required this.total,
    required this.paid,
    required this.customer,
    this.pending,
    this.shopName = '',
    this.upiId,
    this.change,
    this.method,
    this.itemCount = 0,
    this.customerMobile = '',
  });

  final int invoiceId;
  final String? number;
  final double total;
  final bool paid;
  final String customer;

  /// Set when the sale was kept on the phone because there was no internet.
  final QueuedBill? pending;
  final String shopName;
  final String? upiId;

  /// Cash to give back, when the cashier typed what was handed over.
  final double? change;

  /// How the customer paid; null when they pay later.
  final String? method;
  final double itemCount;
  final String customerMobile;

  @override
  State<BillDoneScreen> createState() => _BillDoneScreenState();
}

class _BillDoneScreenState extends State<BillDoneScreen> {
  bool _sharing = false;
  bool _printing = false;

  bool get _offline => widget.pending != null;

  /// The short bill text for WhatsApp, in the words a shop would send.
  String get _whatsAppText {
    final w = widget;
    final count = w.itemCount;
    final lines = <String>[
      if (w.shopName.isNotEmpty) w.shopName,
      if (!_offline && w.number != null) 'Bill ${w.number}',
      '${count.toStringAsFixed(count == count.roundToDouble() ? 0 : 2)} '
          '${count == 1 ? 'item' : 'items'} · ${inr(w.total)}',
      if (w.paid && w.method != null)
        'Paid by ${w.method == 'upi' ? 'UPI' : '${w.method![0].toUpperCase()}${w.method!.substring(1)}'}. Thank you!'
      else if (!w.paid)
        'Amount to pay: ${inr(w.total)}. Thank you!'
      else
        'Thank you!',
    ];
    return lines.join('\n');
  }

  /// Opens WhatsApp with the bill typed out, to the customer's number when
  /// the bill has a customer with a mobile number.
  Future<void> _whatsApp() async {
    final digits = widget.customerMobile.replaceAll(RegExp(r'\D'), '');
    final number = digits.length == 10 ? '91$digits' : digits;
    final uri = Uri.https('wa.me', number.length >= 10 ? '/$number' : '/', {
      'text': _whatsAppText,
    });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      showMessage(context, t('Could not open WhatsApp.'), error: true);
    }
  }

  @override
  void initState() {
    super.initState();
    // Shops that print every bill turn this on once in printer settings.
    final printer = SessionScope.read(context).printer;
    if (printer.autoPrint && printer.printer != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _print());
    }
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      await shareBillPdf(SessionScope.read(context).api, {
        'id': widget.invoiceId,
        'number': widget.number,
        'total': widget.total,
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          t('Could not open sharing on this phone.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _print() async {
    final session = SessionScope.read(context);
    if (session.printer.printer == null) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PrinterScreen()));
      if (!mounted || session.printer.printer == null) return;
    }
    setState(() => _printing = true);
    try {
      if (_offline) {
        await session.printer.printBytes(
          pendingReceipt(
            widget.pending!,
            shopName: widget.shopName,
            upiId: widget.upiId,
          ),
        );
      } else {
        await session.printer.printInvoice(session.api, widget.invoiceId);
      }
      if (mounted) {
        showMessage(
          context,
          t('Sent to {printer}', {'printer': session.printer.printer!.name}),
        );
      }
    } on PrinterException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _offline
        ? AppColors.primary
        : widget.paid
        ? AppColors.success
        : AppColors.warn;
    final soft = _offline
        ? AppColors.primarySoft
        : widget.paid
        ? AppColors.successSoft
        : AppColors.warnSoft;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: LayoutBuilder(
            // Scrolls on small phones; on bigger ones the spacers centre it.
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 48),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      const Spacer(),
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: soft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _offline
                              ? Icons.cloud_upload_outlined
                              : widget.paid
                              ? Icons.check_rounded
                              : Icons.schedule_rounded,
                          color: color,
                          size: 56,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _offline
                            ? t('Sale saved on phone')
                            : widget.paid
                            ? t('Sale complete')
                            : t('Saved to pay later'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        inr(widget.total),
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _offline
                            ? '${t('Bill number pending')} · ${widget.customer}'
                            : '${widget.number ?? t('Bill')} · ${widget.customer}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 16,
                        ),
                      ),
                      if (widget.change != null && widget.change! > 0) ...[
                        const SizedBox(height: 14),
                        Container(
                          key: const Key('give-back'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.successSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            t('Give back {amount}', {
                              'amount': inr(widget.change),
                            }),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                        ),
                      ],
                      if (_offline) ...[
                        const SizedBox(height: 14),
                        OfflineNote(
                          t(
                            'It will be sent by itself when the internet is back, '
                            'and gets its bill number then.',
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          if (!_offline) ...[
                            _DoneAction(
                              icon: Icons.share_rounded,
                              label: t('Share'),
                              busy: _sharing,
                              onTap: _share,
                            ),
                            const SizedBox(width: 10),
                          ],
                          _DoneAction(
                            key: const Key('print-bill'),
                            icon: Icons.print_outlined,
                            label: _offline ? t('Print receipt') : t('Print'),
                            busy: _printing,
                            onTap: _print,
                          ),
                          if (!_offline) ...[
                            const SizedBox(width: 10),
                            _DoneAction(
                              icon: Icons.receipt_long_rounded,
                              label: t('View bill'),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      BillDetailScreen(id: widget.invoiceId),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('send-whatsapp'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 52),
                            foregroundColor: AppColors.success,
                            side: const BorderSide(color: AppColors.success),
                          ),
                          onPressed: _whatsApp,
                          icon: const Icon(Icons.chat_outlined),
                          label: Text(
                            widget.customerMobile
                                        .replaceAll(RegExp(r'\D'), '')
                                        .length >=
                                    10
                                ? t('Send on WhatsApp')
                                : t('Send on WhatsApp (pick a contact)'),
                          ),
                        ),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: Text(t('Next bill')),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(t('Done')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A big square button with the icon above its label.
class _DoneAction extends StatelessWidget {
  const _DoneAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: busy ? null : onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 26,
                  child: busy
                      ? const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : Icon(icon, color: AppColors.primary, size: 26),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
