import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import 'bill_done_screen.dart';
import 'new_bill_screen.dart';

/// Take the money and finish the sale in one step.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.draft});

  final BillDraft draft;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  String _method = 'cash';
  bool _busy = false;
  String? _error;
  String? _upiId;
  String _shopName = '';

  /// One id per sale attempt. Kept on a network failure so a retry can't
  /// bill twice; the server answers a repeat with the first result.
  String? _requestId;

  @override
  void initState() {
    super.initState();
    _loadUpi();
  }

  Future<void> _loadUpi() async {
    final session = SessionScope.read(context);
    _shopName = session.business?.name ?? '';
    try {
      final b = await session.api.item('Business');
      final upi = '${b['upi_id'] ?? ''}'.trim();
      if (mounted) {
        setState(() {
          _upiId = upi.isEmpty ? null : upi;
          _shopName = '${b['name'] ?? _shopName}';
        });
      }
    } catch (_) {}
  }

  String _upiLink(double amount) => Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: {
      'pa': _upiId!,
      'pn': _shopName,
      'am': amount.toStringAsFixed(2),
      'cu': 'INR',
    },
  ).toString();

  Future<void> _complete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    _requestId ??= const Uuid().v4();
    final api = SessionScope.read(context).api;
    final nav = Navigator.of(context);
    try {
      final data = await api.task('Invoice', 'checkout', {
        ...widget.draft.payload(),
        'pos_request_id': _requestId,
        'payment_date': today(),
        'method': _method,
      });
      _requestId = null;
      notifyBillsChanged();
      final done = await nav.push<bool>(
        MaterialPageRoute(
          builder: (_) => BillDoneScreen(
            invoiceId: int.tryParse('${data['invoice_id']}') ?? 0,
            number: data['number']?.toString(),
            total: toNum(data['total'] ?? widget.draft.cart.total),
            paid: true,
            customer: widget.draft.customerName,
          ),
        ),
      );
      nav.pop(done ?? true);
    } on ApiException catch (e) {
      if (!e.isNetwork) _requestId = null;
      if (mounted) {
        setState(
          () => _error = e.isNetwork
              ? 'No connection. Your bill is safe; tap Complete sale again to retry.'
              : e.message,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Customer takes the goods now and pays later (credit). Saved as an
  /// unpaid bill against the customer.
  Future<void> _payLater() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = SessionScope.read(context).api;
    final nav = Navigator.of(context);
    try {
      final created = await api.task(
        'Invoice',
        'create',
        widget.draft.payload(),
      );
      final id = int.tryParse('${created['invoice_id']}') ?? 0;
      final sent = await api.task('Invoice', 'markSent', {'id': id});
      notifyBillsChanged();
      final done = await nav.push<bool>(
        MaterialPageRoute(
          builder: (_) => BillDoneScreen(
            invoiceId: id,
            number: (sent['number'] ?? created['number'])?.toString(),
            total: toNum(created['total'] ?? widget.draft.cart.total),
            paid: false,
            customer: widget.draft.customerName,
          ),
        ),
      );
      nav.pop(done ?? true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.draft.cart.total;
    final tax = widget.draft.cart.tax;
    return Scaffold(
      appBar: AppBar(title: const Text('Payment')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Center(
            child: Column(
              children: [
                Text(
                  widget.draft.customerName,
                  style: const TextStyle(color: AppColors.muted, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(
                  inr(total),
                  style: const TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (tax > 0)
                  Text(
                    'Includes about ${inr(tax)} GST',
                    style: const TextStyle(color: AppColors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'How is the customer paying?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (key, label, icon) in const [
                ('cash', 'Cash', Icons.payments_outlined),
                ('upi', 'UPI', Icons.qr_code_2_rounded),
                ('card', 'Card', Icons.credit_card_rounded),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _MethodTile(
                      icon: icon,
                      label: label,
                      selected: _method == key,
                      onTap: () => setState(() => _method = key),
                    ),
                  ),
                ),
            ],
          ),
          if (_method == 'upi') ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: _upiId == null
                    ? const Text(
                        'Add your shop UPI ID on the web app (Settings > Business) to show a QR here. '
                        'You can still take UPI and tap Complete sale.',
                        style: TextStyle(color: AppColors.muted),
                      )
                    : Column(
                        children: [
                          QrImageView(
                            data: _upiLink(total),
                            size: 200,
                            backgroundColor: Colors.white,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Scan with any UPI app to pay ${inr(total)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            _upiId!,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(
                onPressed: _busy ? null : _complete,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text('Complete sale · ${inr(total)}'),
              ),
              if (widget.draft.client != null) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : _payLater,
                  child: const Text('Customer will pay later'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: selected ? AppColors.primarySoft : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.line,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected ? AppColors.primary : AppColors.muted,
                size: 28,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.primary : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
