import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/events.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/share_bill.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/form_bits.dart';
import 'office/credit_notes.dart';
import 'office/invoice_form_screen.dart';
import 'payment_sheet.dart';
import 'printer_screen.dart';
import '../core/strings.dart';

class BillDetailScreen extends StatefulWidget {
  const BillDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<BillDetailScreen> createState() => _BillDetailScreenState();
}

class _BillDetailScreenState extends State<BillDetailScreen> {
  Map<String, dynamic>? _bill;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _payments = [];
  String? _error;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() => _error = null);
    try {
      // Future.wait rethrows the first ApiException as it is.
      final results = await Future.wait<Object>([
        api.item('Invoice', {'id': widget.id}),
        api
            .list('Invoice:items', {'invoice_id': widget.id})
            .then((r) => r.rows),
        api
            .list('Invoice:payments', {'invoice_id': widget.id})
            .then((r) => r.rows),
      ]);
      final bill = results[0] as Map<String, dynamic>;
      final items = results[1] as List<Map<String, dynamic>>;
      final payments = results[2] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        _bill = bill;
        _items = items;
        _payments = payments;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _markSent() async {
    setState(() => _acting = true);
    try {
      await SessionScope.read(context).api
          .task('Invoice', 'markSent', {'id': widget.id});
      notifyBillsChanged();
      await _load();
      if (mounted) showMessage(context, t('Bill marked as sent'));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _print() async {
    final session = SessionScope.read(context);
    if (session.printer.printer == null) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PrinterScreen()));
      if (!mounted || session.printer.printer == null) return;
    }
    setState(() => _acting = true);
    try {
      await session.printer.printInvoice(session.api, widget.id);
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
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _share() async {
    setState(() => _acting = true);
    try {
      await shareBillPdf(SessionScope.read(context).api, _bill!);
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
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _edit() async {
    final saved = await openInvoiceForm(
      context,
      id: widget.id,
      mode: InvoiceFormMode.edit,
    );
    if (saved == true) {
      await _load();
      if (mounted) showMessage(context, t('Bill updated'));
    }
  }

  Future<void> _duplicate() async {
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'Invoice', 'duplicate', {
      'id': widget.id,
    });
    if (mounted) setState(() => _acting = false);
    final id = int.tryParse('${data?['invoice_id'] ?? ''}');
    if (data == null || id == null || !mounted) return;
    notifyBillsChanged();
    showMessage(context, t('Copied as a new draft bill'));
    nav.pushReplacement(
      MaterialPageRoute(builder: (_) => BillDetailScreen(id: id)),
    );
  }

  Future<void> _cancel() async {
    final ok = await confirm(
      context,
      title: t('Cancel this bill?'),
      body: t(
        'The bill stays in your records as cancelled, and its items go '
        'back into stock. This cannot be undone.',
      ),
      action: t('Cancel bill'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _acting = true);
    final data = await runTask(context, 'Invoice', 'cancel', {'id': widget.id});
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    notifyBillsChanged();
    await _load();
    if (mounted) showMessage(context, t('Bill cancelled'));
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: t('Delete this bill?'),
      body: t(
        'The bill and its payments are removed for good. This cannot be '
        'undone.',
      ),
      action: t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    setState(() => _acting = true);
    final data = await runTask(context, 'Invoice', 'delete', {'id': widget.id});
    if (mounted) setState(() => _acting = false);
    if (data == null || !mounted) return;
    notifyBillsChanged();
    showMessage(context, t('Bill deleted'));
    nav.pop();
  }

  Future<void> _credit() async {
    await openCreditNoteForm(context, widget.id);
    if (mounted) await _load();
  }

  Widget _menu(Map<String, dynamic> bill) {
    final status = '${bill['status'] ?? ''}';
    return PopupMenuButton<String>(
      key: const Key('bill-menu'),
      enabled: !_acting,
      onSelected: (v) => switch (v) {
        'edit' => _edit(),
        'copy' => _duplicate(),
        'cancel' => _cancel(),
        'credit' => _credit(),
        'delete' => _delete(),
        _ => null,
      },
      itemBuilder: (_) => [
        if (status != 'cancelled')
          PopupMenuItem(value: 'edit', child: Text(t('Edit bill'))),
        PopupMenuItem(value: 'copy', child: Text(t('Copy as new bill'))),
        if (status != 'cancelled' && status != 'draft')
          PopupMenuItem(value: 'credit', child: Text(t('Make credit note'))),
        if (status != 'cancelled' && status != 'paid' && status != 'draft')
          PopupMenuItem(value: 'cancel', child: Text(t('Cancel bill'))),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            t('Delete'),
            style: const TextStyle(color: AppColors.danger),
          ),
        ),
      ],
    );
  }

  Future<void> _pay() async {
    final saved = await showRecordPayment(context, _bill!);
    if (saved == true) {
      await _load();
      if (mounted) showMessage(context, t('Payment saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = _bill;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          bill == null ? t('Bill') : '${bill['number'] ?? t('Draft bill')}',
        ),
        actions: [if (bill != null) _menu(bill)],
      ),
      body: bill == null
          ? (_error != null
                ? ErrorRetry(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(onRefresh: _load, child: _body(bill)),
      bottomNavigationBar: bill == null ? null : _actions(bill),
    );
  }

  Widget _body(Map<String, dynamic> bill) {
    final status = '${bill['status'] ?? ''}';
    final due = toNum(bill['amount_due']);
    final tax = toNum(bill['tax_total']);
    final discount = toNum(bill['discount']);
    final roundOff = toNum(bill['round_off']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Avatar('${bill['client_name'] ?? t('Walk-in')}', size: 56),
                const SizedBox(height: 10),
                Text(
                  '${bill['client_name'] ?? t('Walk-in Customer')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if ((bill['client_mobile'] ?? '').toString().isNotEmpty)
                  Text(
                    '${bill['client_mobile']}',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                const SizedBox(height: 14),
                Text(
                  inr(bill['total']),
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                StatusChip(status),
                const SizedBox(height: 10),
                Text(
                  [
                    t('Issued {date}', {'date': shortDate(bill['issue_date'])}),
                    if (due > 0 && status != 'draft')
                      t('due {date}', {'date': shortDate(bill['due_date'])}),
                  ].join(' · '),
                  style: const TextStyle(color: AppColors.muted),
                ),
                if (due > 0 &&
                    status != 'draft' &&
                    toNum(bill['amount_paid']) > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    t('{paid} paid, {due} still due', {
                      'paid': inr(bill['amount_paid']),
                      'due': inr(due),
                    }),
                    style: const TextStyle(
                      color: AppColors.warn,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SectionTitle(t('Items')),
        Card(
          child: Column(
            children: [
              for (final it in _items)
                ListTile(
                  title: Text(
                    '${it['description'] ?? it['product_name'] ?? t('Item')}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${_qty(it['quantity'])} ${it['unit'] ?? ''} × ${inr(it['unit_price'])}'
                    '${toNum(it['gst_rate']) > 0 ? ' · ${t('GST')} ${_qty(it['gst_rate'])}%' : ''}',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  trailing: Text(
                    inr(it['total']),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _row(t('Subtotal'), inr(bill['subtotal'])),
                    if (discount > 0) _row(t('Discount'), '− ${inr(discount)}'),
                    if (tax > 0) _row(t('GST'), inr(tax)),
                    if (roundOff.abs() >= 0.01)
                      _row(t('Round off'), inr(roundOff)),
                    const SizedBox(height: 6),
                    _row(t('Total'), inr(bill['total']), bold: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_payments.isNotEmpty) ...[
          SectionTitle(t('Payments')),
          Card(
            child: Column(
              children: [
                for (final p in _payments)
                  ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.successSoft,
                      child: Icon(
                        Icons.check_rounded,
                        color: AppColors.success,
                      ),
                    ),
                    title: Text(
                      inr(p['amount']),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${'${p['method'] ?? ''}'.toUpperCase()} · ${shortDate(p['payment_date'])}'
                      '${(p['reference'] ?? '').toString().isNotEmpty ? ' · ${p['reference']}' : ''}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget? _actions(Map<String, dynamic> bill) {
    final status = '${bill['status'] ?? ''}';
    final canPay =
        toNum(bill['amount_due']) > 0 &&
        status != 'draft' &&
        status != 'cancelled';
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            if (status == 'draft' || canPay) ...[
              // A main action needs the room, so Share and Print become icons.
              IconButton.outlined(
                tooltip: t('Share'),
                style: IconButton.styleFrom(
                  fixedSize: const Size(52, 52),
                  side: const BorderSide(color: AppColors.line),
                ),
                onPressed: _acting ? null : _share,
                icon: const Icon(Icons.share_rounded),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: t('Print'),
                style: IconButton.styleFrom(
                  fixedSize: const Size(52, 52),
                  side: const BorderSide(color: AppColors.line),
                ),
                onPressed: _acting ? null : _print,
                icon: const Icon(Icons.print_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _acting
                      ? null
                      : status == 'draft'
                      ? _markSent
                      : _pay,
                  child: Text(
                    status == 'draft' ? t('Mark sent') : t('Record payment'),
                  ),
                ),
              ),
            ] else ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _acting ? null : _share,
                  icon: const Icon(Icons.share_rounded),
                  label: Text(t('Share')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _acting ? null : _print,
                  icon: const Icon(Icons.print_outlined),
                  label: Text(t('Print')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _qty(dynamic v) {
    final n = toNum(v);
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toString();
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? AppColors.ink : AppColors.muted,
              fontWeight: bold ? FontWeight.w700 : null,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            fontSize: bold ? 18 : 15,
          ),
        ),
      ],
    ),
  );
}
