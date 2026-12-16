import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/share_bill.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'bill_detail_screen.dart';

/// Shown after a sale. Pops true for Next bill, false for Done.
class BillDoneScreen extends StatefulWidget {
  const BillDoneScreen({
    super.key,
    required this.invoiceId,
    required this.number,
    required this.total,
    required this.paid,
    required this.customer,
  });

  final int invoiceId;
  final String? number;
  final double total;
  final bool paid;
  final String customer;

  @override
  State<BillDoneScreen> createState() => _BillDoneScreenState();
}

class _BillDoneScreenState extends State<BillDoneScreen> {
  bool _sharing = false;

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
          'Could not open sharing on this phone.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.paid ? AppColors.success : AppColors.warn;
    final soft = widget.paid ? AppColors.successSoft : AppColors.warnSoft;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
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
                    widget.paid ? Icons.check_rounded : Icons.schedule_rounded,
                    color: color,
                    size: 56,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  widget.paid ? 'Sale complete' : 'Saved to pay later',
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
                  '${widget.number ?? 'Bill'} · ${widget.customer}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 16),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _sharing ? null : _share,
                        icon: _sharing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.share_rounded),
                        label: const Text('Share bill'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                BillDetailScreen(id: widget.invoiceId),
                          ),
                        ),
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: const Text('View bill'),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Next bill'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
