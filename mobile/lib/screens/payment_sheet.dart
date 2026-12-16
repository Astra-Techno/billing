import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../core/strings.dart';

/// Ways to record a payment. The label is English; show it with [t].
const paymentMethods = <(String, String, IconData)>[
  ('cash', 'Cash', Icons.payments_outlined),
  ('upi', 'UPI', Icons.qr_code_2_rounded),
  ('card', 'Card', Icons.credit_card_rounded),
  ('neft', 'Bank', Icons.account_balance_outlined),
  ('cheque', 'Cheque', Icons.edit_document),
];

/// Bottom sheet to record money received against an existing bill.
/// Returns true when a payment was saved.
Future<bool?> showRecordPayment(
  BuildContext context,
  Map<String, dynamic> bill,
) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => _PaymentSheet(bill: bill),
  );
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.bill});

  final Map<String, dynamic> bill;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final TextEditingController _amount;
  final _reference = TextEditingController();
  String _method = 'cash';
  bool _busy = false;
  String? _error;

  double get _due => toNum(widget.bill['amount_due']);

  @override
  void initState() {
    super.initState();
    final due = _due;
    _amount = TextEditingController(
      text: due == due.roundToDouble()
          ? due.toStringAsFixed(0)
          : due.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      setState(() => _error = t('Enter the amount received.'));
      return;
    }
    if (amount > _due + 0.01) {
      setState(
        () => _error = t('That is more than the {amount} due on this bill.', {
          'amount': inr(_due),
        }),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await SessionScope.read(context).api.task('Payment', 'record', {
        'invoice_id': widget.bill['id'],
        'amount': amount,
        'method': _method,
        'reference': _reference.text.trim().isEmpty
            ? null
            : _reference.text.trim(),
        'payment_date': today(),
      });
      notifyBillsChanged();
      nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Record payment'),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            t('{amount} due on {bill}', {
              'amount': inr(_due),
              'bill': widget.bill['number'] ?? t('this bill'),
            }),
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              prefixText: '₹ ',
              labelText: t('Amount received'),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (key, label, icon) in paymentMethods)
                ChoiceChip(
                  avatar: Icon(
                    icon,
                    size: 18,
                    color: _method == key ? AppColors.primary : AppColors.muted,
                  ),
                  label: Text(t(label)),
                  selected: _method == key,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _method = key),
                ),
            ],
          ),
          if (_method != 'cash') ...[
            const SizedBox(height: 14),
            TextField(
              controller: _reference,
              decoration: InputDecoration(
                labelText: _method == 'upi'
                    ? t('UPI reference (optional)')
                    : t('Reference (optional)'),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(t('Save payment')),
          ),
        ],
      ),
    );
  }
}

/// Used by screens that only need the snack bar after the sheet closes.
Future<void> recordPaymentAndTell(
  BuildContext context,
  Map<String, dynamic> bill,
) async {
  final saved = await showRecordPayment(context, bill);
  if (saved == true && context.mounted) {
    showMessage(context, t('Payment saved'));
  }
}
