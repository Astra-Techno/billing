import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/strings.dart';
import '../../main.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../customer_picker.dart';

/// The words and colours for a quote, credit note or challan status.
class DocStatus extends StatelessWidget {
  const DocStatus(this.status, {super.key});

  final String status;

  static (String, Color, Color) look(String status) {
    const grey = Color(0xFFF1F2F4);
    return switch (status) {
      'draft' => (t('Draft'), AppColors.muted, grey),
      'sent' => (t('Sent'), AppColors.primary, AppColors.primarySoft),
      'accepted' => (t('Accepted'), AppColors.success, AppColors.successSoft),
      'declined' => (t('Declined'), AppColors.danger, AppColors.dangerSoft),
      'expired' => (t('Expired'), AppColors.warn, AppColors.warnSoft),
      'converted' => (t('Billed'), AppColors.success, AppColors.successSoft),
      'issued' => (t('Issued'), AppColors.primary, AppColors.primarySoft),
      'adjusted' => (t('Adjusted'), AppColors.success, AppColors.successSoft),
      'refunded' => (t('Refunded'), AppColors.success, AppColors.successSoft),
      'delivered' => (t('Delivered'), AppColors.success, AppColors.successSoft),
      'cancelled' => (t('Cancelled'), AppColors.muted, grey),
      'recorded' => (t('Unpaid'), AppColors.primary, AppColors.primarySoft),
      'partial' => (t('Part paid'), AppColors.warn, AppColors.warnSoft),
      'paid' => (t('Paid'), AppColors.success, AppColors.successSoft),
      'received' => (t('Received'), AppColors.success, AppColors.successSoft),
      'unpaid' => (t('Not paid'), AppColors.warn, AppColors.warnSoft),
      'pending' => (t('Waiting'), AppColors.warn, AppColors.warnSoft),
      'approved' => (t('Approved'), AppColors.success, AppColors.successSoft),
      'rejected' => (t('Rejected'), AppColors.danger, AppColors.dangerSoft),
      _ => (status, AppColors.muted, grey),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = look(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// What one row of a document list shows.
typedef DocRow = ({String title, String subtitle, num? amount, String status});

/// A searchable list of one kind of document (quotes, credit notes or
/// challans), with status chips along the top, as the web lists have.
class DocListScreen extends StatefulWidget {
  const DocListScreen({
    super.key,
    required this.title,
    required this.query,
    required this.sortBy,
    required this.searchHint,
    required this.filters,
    required this.row,
    required this.open,
    required this.addLabel,
    required this.add,
    this.emptyText,
  });

  final String title;

  /// The list query, e.g. `Quote`.
  final String query;
  final String sortBy;
  final String searchHint;

  /// Status filters: null shows every status.
  final List<(String?, String)> filters;
  final DocRow Function(Map<String, dynamic>) row;

  /// Opens one document. Returns true when it changed.
  final Future<Object?> Function(BuildContext, Map<String, dynamic>) open;
  final String addLabel;
  final Future<Object?> Function(BuildContext) add;
  final String? emptyText;

  @override
  State<DocListScreen> createState() => _DocListScreenState();
}

class _DocListScreenState extends State<DocListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String? _status;
  List<Map<String, dynamic>> _rows = [];
  int _total = 0;
  bool _loading = true;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final q = _search.text.trim();
    try {
      final res = await SessionScope.read(context).api.list(widget.query, {
        'limit': 100,
        'sort_by': widget.sortBy,
        'sort_order': 'desc',
        if (q.isNotEmpty) 'filter.search': '%$q%',
        'filter.status': ?_status,
      });
      if (!mounted || seq != _seq) return;
      setState(() {
        _rows = res.rows;
        _total = res.total;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _after(Future<Object?> action) async {
    await action;
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('doc-add'),
        onPressed: () => _after(widget.add(context)),
        icon: const Icon(Icons.add_rounded),
        label: Text(widget.addLabel),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), _load);
              },
              decoration: InputDecoration(
                hintText: widget.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final (key, label) in widget.filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('doc-filter-${key ?? 'all'}'),
                      label: Text(label),
                      selected: _status == key,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _status = key);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _error != null
                  ? ListView(children: [ErrorRetry(_error!, onRetry: _load)])
                  : _loading && _rows.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                  ? ListView(
                      children: [
                        EmptyNote(widget.emptyText ?? t('Nothing here yet.')),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                      children: [
                        if (_total > _rows.length)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              t(
                                'Showing {n} of {total}. Search to find more.',
                                {'n': _rows.length, 'total': _total},
                              ),
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ),
                        Card(
                          child: Column(
                            children: [for (final r in _rows) _tile(r)],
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

  Widget _tile(Map<String, dynamic> r) {
    final row = widget.row(r);
    return ListTile(
      key: Key('doc-${r['id']}'),
      onTap: () => _after(widget.open(context, r)),
      title: Text(
        row.title,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        row.subtitle,
        style: const TextStyle(color: AppColors.muted),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (row.amount != null)
            Text(
              inr(row.amount),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 2),
          DocStatus(row.status),
        ],
      ),
    );
  }
}

/// The top card of a document page: who it is for, the amount and status.
class DocHeader extends StatelessWidget {
  const DocHeader({
    super.key,
    required this.name,
    this.mobile,
    this.amount,
    required this.status,
    required this.lines,
  });

  final String name;
  final String? mobile;
  final num? amount;
  final String status;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Avatar(name, size: 56),
          const SizedBox(height: 10),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if ((mobile ?? '').isNotEmpty)
            Text(mobile!, style: const TextStyle(color: AppColors.muted)),
          if (amount != null) ...[
            const SizedBox(height: 14),
            Text(
              inr(amount),
              style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
            ),
          ],
          const SizedBox(height: 8),
          DocStatus(status),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The customer field on a quote or challan form, or the supplier field on
/// a purchase form. These need someone, so there is no walk-in choice.
class CustomerField extends StatelessWidget {
  const CustomerField({
    super.key,
    required this.client,
    required this.onPicked,
    this.fieldKey = const Key('doc-customer'),
    this.supplier = false,
  });

  final bool supplier;
  final Map<String, dynamic>? client;
  final ValueChanged<Map<String, dynamic>> onPicked;
  final Key fieldKey;

  @override
  Widget build(BuildContext context) => InkWell(
    key: fieldKey,
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      final pick = await Navigator.of(context).push<CustomerPick>(
        MaterialPageRoute(builder: (_) => CustomerPicker(supplier: supplier)),
      );
      if (pick != null) onPicked(pick.client);
    },
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: supplier ? t('Supplier') : t('Customer'),
        suffixIcon: const Icon(Icons.chevron_right_rounded),
      ),
      child: Text(
        client == null
            ? (supplier ? t('Pick a supplier') : t('Pick a customer'))
            : '${client!['name']}',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: client == null ? AppColors.muted : null,
        ),
      ),
    ),
  );
}
