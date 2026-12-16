import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../main.dart';
import '../theme.dart';
import 'bill_done_screen.dart';
import 'new_bill_screen.dart';
import '../core/strings.dart';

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

  /// The last attempt failed for want of a connection, so the sale can be
  /// kept on the phone instead.
  bool _canSaveOffline = false;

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
    final scope = scopeOf(session.api);
    _shopName = session.business?.name ?? '';
    try {
      final b = await _shopDetails(session.api);
      final upi = '${b['upi_id'] ?? ''}'.trim();
      final name = '${b['name'] ?? _shopName}';
      session.cache
          .saveShop(scope, name: name, upiId: upi.isEmpty ? null : upi)
          .catchError((_) {});
      if (mounted) {
        setState(() {
          _upiId = upi.isEmpty ? null : upi;
          _shopName = name;
        });
      }
    } catch (_) {
      // No signal: the UPI QR still works from the saved shop details.
      final saved = await session.cache.loadShop(scope).catchError((_) => null);
      if (saved != null && mounted) {
        setState(() {
          _upiId = saved.upiId;
          _shopName = saved.name ?? _shopName;
        });
      }
    }
  }

  /// The slim shop read (no bank details). Servers from before it existed
  /// answer 404, so fall back to the full read there.
  Future<Map<String, dynamic>> _shopDetails(ApiClient api) async {
    try {
      return await api.item('Business:counter');
    } on ApiException catch (e) {
      if (e.status == 404) return api.item('Business');
      rethrow;
    }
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

  /// The checkout request for this attempt. The dates are fixed when the
  /// attempt starts, so a sale sent later keeps the day it was made.
  Map<String, dynamic>? _body;

  Future<void> _complete() async {
    setState(() {
      _busy = true;
      _error = null;
      _canSaveOffline = false;
    });
    _requestId ??= const Uuid().v4();
    // A new payment method after a failed try is a new request body, but
    // keeps the same id so the server still sees one sale.
    final session = SessionScope.read(context);
    final shiftId = _body?['shift_id'] ?? session.shift.id;
    _body = {
      ...(_body ?? widget.draft.payload()),
      'pos_request_id': _requestId,
      'payment_date': _body?['payment_date'] ?? today(),
      'method': _method,
      // The sale counts in the cashier's open shift; kept with the sale if
      // it waits on the phone, and ignored by the server once that shift
      // is closed.
      'shift_id': ?shiftId,
    };
    final api = session.api;
    final nav = Navigator.of(context);
    try {
      final data = await api.task('Invoice', 'checkout', _body!);
      _requestId = null;
      _body = null;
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
      if (!e.isNetwork) {
        _requestId = null;
        _body = null;
      }
      if (mounted) {
        setState(() {
          _canSaveOffline = e.isNetwork;
          _error = e.isNetwork
              ? t(
                  'No internet right now. Try again, or keep this sale on the phone and it will be sent by itself when the internet is back.',
                )
              : e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Keeps the sale on the phone with the same request id, so even if the
  /// first try did reach the server, sending it later can't bill twice.
  Future<void> _saveOffline() async {
    final session = SessionScope.read(context);
    final nav = Navigator.of(context);
    final body = _body;
    if (body == null || _requestId == null) return;
    final cart = widget.draft.cart;
    final bill = QueuedBill(
      id: _requestId!,
      scope: scopeOf(session.api),
      body: {...body, 'method': _method},
      total: cart.total,
      customer: widget.draft.customerName,
      lines: [
        for (final l in cart.lines)
          {
            'name': l.name,
            'qty': l.quantity,
            'unit': l.unit,
            'amount': (l.total * 100).roundToDouble() / 100,
          },
      ],
      createdAt: DateTime.now(),
    );
    setState(() => _busy = true);
    try {
      await session.offline.add(bill);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = t('Could not save on this phone. Please try again.');
        });
      }
      return;
    }
    _requestId = null;
    _body = null;
    final done = await nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => BillDoneScreen(
          invoiceId: 0,
          number: null,
          total: cart.total,
          paid: true,
          customer: widget.draft.customerName,
          pending: bill,
          shopName: _shopName,
          upiId: _upiId,
        ),
      ),
    );
    nav.pop(done ?? true);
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
      appBar: AppBar(title: Text(t('Payment'))),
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
                    t('Includes about {amount} GST', {'amount': inr(tax)}),
                    style: const TextStyle(color: AppColors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            t('How is the customer paying?'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (key, label, icon) in [
                ('cash', t('Cash'), Icons.payments_outlined),
                ('upi', t('UPI'), Icons.qr_code_2_rounded),
                ('card', t('Card'), Icons.credit_card_rounded),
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
                    ? Text(
                        t(
                          'Add your shop UPI ID on the web app (Settings > Business) to show a QR here. '
                          'You can still take UPI and tap Complete sale.',
                        ),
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
                            t('Scan with any UPI app to pay {amount}', {
                              'amount': inr(total),
                            }),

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
            if (_canSaveOffline) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('save-offline'),
                onPressed: _busy ? null : _saveOffline,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(t('Keep on phone, send later')),
              ),
            ],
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
                    : Text(
                        t('Complete sale · {amount}', {'amount': inr(total)}),
                      ),
              ),
              if (widget.draft.client != null) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : _payLater,
                  child: Text(t('Customer will pay later')),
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
