import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/statement.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/form_bits.dart';
import '../bill_detail_screen.dart';

/// A customer's statement: bills, payments and the running balance for a
/// period, with the balance brought forward. Shares as a spreadsheet file.
class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key, required this.clientId, this.name});

  final int clientId;
  final String? name;

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  late String _from = ymd(financialYearStart(DateTime.now()));
  String _to = today();
  Map<String, dynamic> _client = {};
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _payments = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        api.item('Client', {'id': widget.clientId}),
        api
            .list('Invoice', {
              'filter.client_id': widget.clientId,
              'sort_by': 'i.issue_date',
              'sort_order': 'asc',
              'limit': 1000,
            })
            .then((r) => r.rows),
        api
            .list('Payment', {
              'filter.client_id': widget.clientId,
              'sort_by': 'p.payment_date',
              'sort_order': 'asc',
              'limit': 1000,
            })
            .then((r) => r.rows),
      ]);
      if (!mounted) return;
      setState(() {
        _client = results[0] as Map<String, dynamic>;
        _invoices = results[1] as List<Map<String, dynamic>>;
        _payments = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Statement get _statement =>
      Statement(invoices: _invoices, payments: _payments, from: _from, to: _to);

  String get _name => '${_client['name'] ?? widget.name ?? ''}';

  Future<void> _share() async {
    final s = _statement;
    final file =
        '${_name.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')}-statement.csv';
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(s.toCsv()),
              mimeType: 'text/csv',
              name: file,
            ),
          ],
          fileNameOverrides: [file],
          text:
              'Statement for $_name, $_from to $_to. '
              'Balance ${inr(s.closing.abs())} '
              '${s.closing >= 0 ? 'due' : 'in advance'}.',
        ),
      );
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          t('Could not open sharing on this phone.'),
          error: true,
        );
      }
    }
  }

  String _bal(double v) => v.abs() < 0.005
      ? inr(0)
      : v > 0
      ? t('{amount} due', {'amount': inr(v)})
      : t('{amount} advance', {'amount': inr(-v)});

  @override
  Widget build(BuildContext context) {
    final s = _loading || _error != null ? null : _statement;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Statement')),
        actions: [
          if (s != null)
            IconButton(
              key: const Key('statement-share'),
              tooltip: t('Share'),
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: _share,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorRetry(_error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Text(
                    _name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DateInput(
                          t('From'),
                          _from,
                          onChanged: (d) => setState(() => _from = d),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DateInput(
                          t('To'),
                          _to,
                          onChanged: (d) => setState(() => _to = d),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FormSection(
                    children: [
                      Column(
                        children: [
                          InfoRow(t('Brought forward'), _bal(s!.opening)),
                          InfoRow(t('Billed'), inr(s.billed)),
                          InfoRow(t('Paid'), inr(s.paid)),
                          const Divider(),
                          InfoRow(t('Balance'), _bal(s.closing), bold: true),
                        ],
                      ),
                    ],
                  ),
                  if (s.rows.isEmpty)
                    EmptyNote(t('Nothing in this period.'))
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final r in s.rows)
                            ListTile(
                              onTap: r.invoiceId == null
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            BillDetailScreen(id: r.invoiceId!),
                                      ),
                                    ),
                              leading: Icon(
                                r.isBill
                                    ? Icons.receipt_long_outlined
                                    : Icons.payments_outlined,
                                color: r.isBill
                                    ? AppColors.primary
                                    : AppColors.success,
                              ),
                              title: Text(
                                r.isBill
                                    ? t('Bill {ref}', {'ref': r.ref})
                                    : t('Payment'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  shortDate(r.date),
                                  if (!r.isBill && r.ref.isNotEmpty) r.ref,
                                ].join(' · '),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    r.isBill
                                        ? inr(r.debit)
                                        : '− ${inr(r.credit)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: r.isBill
                                          ? AppColors.ink
                                          : AppColors.success,
                                    ),
                                  ),
                                  Text(
                                    _bal(r.balance),
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
