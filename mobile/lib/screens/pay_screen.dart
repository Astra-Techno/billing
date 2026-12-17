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

  /// Cash the customer handed over, as typed on the keypad.
  String _cash = '';

  double? get _received => _cash.isEmpty ? null : double.tryParse(_cash);

  /// What to give back, when cash covers the bill.
  double? get _change {
    final r = _received;
    final total = widget.draft.cart.total;
    if (_method != 'cash' || r == null || r < total) return null;
    return r - total;
  }

  BillDoneScreen _done({
    required int invoiceId,
    required String? number,
    required double total,
    required bool paid,
    QueuedBill? pending,
  }) => BillDoneScreen(
    invoiceId: invoiceId,
    number: number,
    total: total,
    paid: paid,
    customer: widget.draft.customerName,
    pending: pending,
    shopName: _shopName,
    upiId: _upiId,
    change: paid ? _change : null,
    method: paid ? _method : null,
    itemCount: widget.draft.cart.itemCount,
    customerMobile: '${widget.draft.client?['mobile'] ?? ''}',
  );

  void _key(String k) {
    setState(() {
      if (k == 'back') {
        if (_cash.isNotEmpty) _cash = _cash.substring(0, _cash.length - 1);
      } else if (_cash.length < 7) {
        _cash = (_cash == '0' ? '' : _cash) + k;
        if (_cash.startsWith('0') && _cash.length > 1) {
          _cash = _cash.replaceFirst(RegExp(r'^0+'), '');
        }
      }
    });
  }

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
          builder: (_) => _done(
            invoiceId: int.tryParse('${data['invoice_id']}') ?? 0,
            number: data['number']?.toString(),
            total: toNum(data['total'] ?? widget.draft.cart.total),
            paid: true,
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
        builder: (_) => _done(
          invoiceId: 0,
          number: null,
          total: cart.total,
          paid: true,
          pending: bill,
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
          builder: (_) => _done(
            invoiceId: id,
            number: (sent['number'] ?? created['number'])?.toString(),
            total: toNum(created['total'] ?? widget.draft.cart.total),
            paid: false,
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
          if (_method == 'cash') ...[
            const SizedBox(height: 16),
            _CashPanel(
              total: total,
              typed: _cash,
              change: _change,
              onKey: _key,
              onQuick: (v) => setState(() => _cash = v.toStringAsFixed(0)),
            ),
          ],
          if (_method == 'upi') ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: _upiId == null
                    ? Text(
                        t(
                          'Add your shop UPI ID under More, Settings, Payment details to show a QR here. '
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

/// Notes a customer is likely to hand over for [total]: the exact amount
/// and the next round amounts above it.
List<double> quickCash(double total) {
  final out = <double>{total.ceilToDouble()};
  for (final step in [10, 50, 100, 500, 2000]) {
    final v = (total / step).ceil() * step.toDouble();
    if (v > total) out.add(v);
  }
  final list = out.toList()..sort();
  return list.take(4).toList();
}

/// Type the cash handed over and see what to give back.
class _CashPanel extends StatelessWidget {
  const _CashPanel({
    required this.total,
    required this.typed,
    required this.change,
    required this.onKey,
    required this.onQuick,
  });

  final double total;
  final String typed;
  final double? change;
  final ValueChanged<String> onKey;
  final ValueChanged<double> onQuick;

  @override
  Widget build(BuildContext context) {
    final received = typed.isEmpty ? null : double.tryParse(typed);
    final short = received != null && received < total
        ? total - received
        : null;
    return Card(
      key: const Key('cash-panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('Cash received'),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  received == null ? '₹ —' : inr(received),
                  key: const Key('cash-received'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            // Always there, so the keypad never moves while typing.
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: change != null
                    ? AppColors.successSoft
                    : short != null
                    ? AppColors.warnSoft
                    : AppColors.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                change != null
                    ? t('Give back {amount}', {'amount': inr(change)})
                    : short != null
                    ? t('{amount} more to collect', {'amount': inr(short)})
                    : t('Type the cash the customer gave'),
                key: const Key('cash-change'),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: change != null || short != null ? 18 : 15,
                  fontWeight: change != null || short != null
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: change != null
                      ? AppColors.success
                      : short != null
                      ? AppColors.warn
                      : AppColors.muted,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in quickCash(total))
                  ActionChip(label: Text(inr(v)), onPressed: () => onQuick(v)),
              ],
            ),
            const SizedBox(height: 8),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['00', '0', 'back'],
            ])
              Row(
                children: [
                  for (final k in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: SizedBox(
                          height: 48,
                          child: TextButton(
                            key: Key('cash-key-$k'),
                            style: TextButton.styleFrom(
                              backgroundColor: AppColors.bg,
                              foregroundColor: AppColors.ink,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => onKey(k),
                            child: k == 'back'
                                ? Icon(
                                    Icons.backspace_outlined,
                                    semanticLabel: t('Delete'),
                                  )
                                : Text(
                                    k,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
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
