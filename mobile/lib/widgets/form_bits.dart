import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/line_item.dart';
import '../core/paged_list.dart';
import '../core/reference.dart';
import '../core/strings.dart';
import '../main.dart';
import '../theme.dart';
import 'common.dart';

/// A white card with a heading, holding a few fields of a form.
class FormSection extends StatelessWidget {
  const FormSection({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  title!,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ..._spaced(children),
          ],
        ),
      ),
    ),
  );

  static List<Widget> _spaced(List<Widget> items) => [
    for (var i = 0; i < items.length; i++) ...[
      if (i > 0) const SizedBox(height: 12),
      items[i],
    ],
  ];
}

/// A labelled text box.
class TextInput extends StatelessWidget {
  const TextInput(
    this.label,
    this.controller, {
    super.key,
    this.hint,
    this.keyboard,
    this.maxLines = 1,
    this.capitalization = TextCapitalization.sentences,
    this.onChanged,
    this.prefix,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final int maxLines;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;
  final String? prefix;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: keyboard,
    maxLines: maxLines,
    minLines: 1,
    enabled: enabled,
    textCapitalization: keyboard == null
        ? capitalization
        : TextCapitalization.none,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
    ),
  );
}

/// Number keyboard for amounts and quantities.
const moneyKeyboard = TextInputType.numberWithOptions(decimal: true);

/// A date box that opens the calendar. [value] is yyyy-MM-dd or empty.
class DateInput extends StatelessWidget {
  const DateInput(
    this.label,
    this.value, {
    super.key,
    required this.onChanged,
    this.allowEmpty = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool allowEmpty;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(value);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: d ?? now,
          firstDate: DateTime(now.year - 10),
          lastDate: DateTime(now.year + 10),
        );
        if (picked != null) onChanged(ymd(picked));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: allowEmpty && d != null
              ? IconButton(
                  tooltip: t('Clear'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => onChanged(''),
                )
              : const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(
          d == null ? t('Not set') : longDate(d),
          style: TextStyle(color: d == null ? AppColors.muted : null),
        ),
      ),
    );
  }
}

/// "16 Dec 2026", in the app's language.
String longDate(DateTime d) => DateFormat('d MMM yyyy', dateLocale).format(d);

/// A drop-down of fixed choices. Each option is (value, words to show).
class ChoiceInput<T> extends StatelessWidget {
  const ChoiceInput(
    this.label,
    this.value,
    this.options, {
    super.key,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final known = options.any((o) => o.$1 == value);
    return DropdownButtonFormField<T>(
      // A new key when the value changes from outside (e.g. a customer's
      // state filled in), since the field only reads initialValue once.
      key: ValueKey<Object?>(known ? value : null),
      initialValue: known ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final (v, words) in options)
          DropdownMenuItem(
            value: v,
            child: Text(words, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// A switch with words, for yes-or-no settings.
class SwitchInput extends StatelessWidget {
  const SwitchInput(
    this.label,
    this.value, {
    super.key,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: subtitle == null ? null : Text(subtitle!),
    value: value,
    onChanged: onChanged,
  );
}

/// Picks an Indian state. [value] is the state's id.
class StateInput extends StatelessWidget {
  const StateInput(
    this.label,
    this.value, {
    super.key,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.read(context).api;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Reference.states(api),
      builder: (context, snap) {
        final states = snap.data ?? const [];
        return ChoiceInput<int>(label, value, [
          for (final s in states)
            (int.tryParse('${s['id']}') ?? 0, '${s['name']}'),
        ], onChanged: onChanged);
      },
    );
  }
}

/// One label and value on a detail screen.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 18 : 15,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Asks a yes-or-no question. [danger] colours the yes button red.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? body,
  required String action,
  bool danger = false,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(t('Cancel')),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  minimumSize: const Size(0, 44),
                )
              : FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return yes == true;
}

/// Runs one server task and shows what happened. Returns the task's data,
/// or null when it failed (the server's words are shown).
Future<Map<String, dynamic>?> runTask(
  BuildContext context,
  String name,
  String method,
  Map<String, dynamic> data, {
  String? done,
}) async {
  try {
    final res = await SessionScope.read(context).api.task(name, method, data);
    if (done != null && context.mounted) showMessage(context, done);
    return res;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);
    return null;
  }
}

/// A big save button that shows a spinner while saving.
class SaveBar extends StatelessWidget {
  const SaveBar({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: FilledButton(
        key: const Key('form-save'),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    ),
  );
}

/// A red note at the top of a form when saving failed.
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key});

  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.dangerSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(text!, style: const TextStyle(color: AppColors.danger)),
        );
}

/// Parses a typed amount, allowing commas. Empty is zero.
double parseAmount(String s) =>
    double.tryParse(s.replaceAll(',', '').trim()) ?? 0;

/// Shows a number without needless ".0", for an edit box.
String plainNumber(num n) =>
    n == n.roundToDouble() ? n.toStringAsFixed(0) : '$n';

/// Lets the user pick one of the shop's items. [buying] shows the purchase
/// price. Returns the item as `list/Product` sends it.
Future<Map<String, dynamic>?> pickProduct(
  BuildContext context, {
  bool buying = false,
}) => Navigator.of(context).push<Map<String, dynamic>>(
  MaterialPageRoute(builder: (_) => _ProductPicker(buying: buying)),
);

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({required this.buying});

  final bool buying;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  late final _list = PagedRows(_fetch);
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> get _rows => _list.rows;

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

  Future<ListPage> _fetch(int page, int limit) {
    final q = _search.text.trim();
    return SessionScope.read(context).api.list('Product', {
      'limit': limit,
      'page': page,
      'filter.active': 1,
      'sort_by': 'p.name',
      'sort_order': 'asc',
      if (q.isNotEmpty) 'filter.search': '%$q%',
    });
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      if (!await _list.reset() || !mounted) return;
      setState(() => _loading = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// Near the end of a scroll; after a failed page, waits for Show more.
  void _autoMore() {
    if (!_list.failed) _more();
  }

  /// Adds the next page, near the end of the list or on Show more.
  Future<void> _more() async {
    if (!mounted || !_list.hasMore || _list.loadingMore) return;
    final fetching = _list.more();
    setState(() {}); // shows the spinner
    try {
      await fetching;
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Choose item'))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _search,
            autofocus: true,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _load);
            },
            decoration: InputDecoration(
              hintText: t('Item name, HSN or SKU'),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? ErrorRetry(_error!, onRetry: _load)
              : _rows.isEmpty
              ? EmptyNote(t('No item found.'), icon: Icons.inventory_2_outlined)
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) => nearListEnd(n, _autoMore),
                  child: ListView.separated(
                    key: const Key('product-picker-list'),
                    itemCount: _rows.length + (_list.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      if (i == _rows.length) {
                        return LoadMoreRow(
                          loading: _list.loadingMore,
                          shown: _rows.length,
                          total: _list.total,
                          onMore: _more,
                        );
                      }
                      final p = _rows[i];
                      return ListTile(
                        onTap: () => Navigator.of(context).pop(p),
                        title: Text(
                          '${p['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if ('${p['hsn_sac'] ?? ''}'.isNotEmpty)
                              'HSN ${p['hsn_sac']}',
                            t('GST {rate}%', {
                              'rate': plainNumber(toNum(p['gst_rate'])),
                            }),
                          ].join(' · '),
                        ),
                        trailing: Text(
                          inr(
                            widget.buying && toNum(p['purchase_price']) > 0
                                ? p['purchase_price']
                                : p['price'],
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}

/// Result of editing a line: the changed line, or a request to remove it.
sealed class LineEdit {}

class LineChanged extends LineEdit {
  LineChanged(this.item);
  final LineItem item;
}

class LineRemoved extends LineEdit {}

/// Opens a sheet to change one line. [withPrices] is false for delivery
/// challans, which carry quantities only; [withBatch] adds batch and expiry.
Future<LineEdit?> editLine(
  BuildContext context,
  LineItem item, {
  bool withPrices = true,
  bool withDiscount = true,
  bool withBatch = false,
  bool isNew = false,
}) => showModalBottomSheet<LineEdit>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) => _LineSheet(
    item: item.copy(),
    withPrices: withPrices,
    withDiscount: withDiscount,
    withBatch: withBatch,
    isNew: isNew,
  ),
);

class _LineSheet extends StatefulWidget {
  const _LineSheet({
    required this.item,
    required this.withPrices,
    required this.withDiscount,
    required this.withBatch,
    required this.isNew,
  });

  final LineItem item;
  final bool withPrices;
  final bool withDiscount;
  final bool withBatch;
  final bool isNew;

  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  late final LineItem it = widget.item;
  late final _desc = TextEditingController(text: it.description);
  late final _hsn = TextEditingController(text: it.hsnSac);
  late final _qty = TextEditingController(text: plainNumber(it.quantity));
  late final _price = TextEditingController(
    text: it.unitPrice == 0 ? '' : plainNumber(it.unitPrice),
  );
  late final _disc = TextEditingController(
    text: it.discountPct == 0 ? '' : plainNumber(it.discountPct),
  );
  late final _batch = TextEditingController(text: it.batchNo);
  String? _error;

  @override
  void dispose() {
    for (final c in [_desc, _hsn, _qty, _price, _disc, _batch]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final qty = parseAmount(_qty.text);
    if (_desc.text.trim().isEmpty) {
      setState(() => _error = t('Type what the item is.'));
      return;
    }
    if (qty <= 0) {
      setState(() => _error = t('Quantity must be more than zero.'));
      return;
    }
    it
      ..description = _desc.text.trim()
      ..hsnSac = _hsn.text.trim()
      ..quantity = qty
      ..unitPrice = parseAmount(_price.text)
      ..discountPct = parseAmount(_disc.text).clamp(0, 100).toDouble()
      ..batchNo = _batch.text.trim();
    Navigator.pop(context, LineChanged(it));
  }

  @override
  Widget build(BuildContext context) {
    final units = {...defaultUnits, it.unit}.toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.isNew ? t('Add item') : t('Change item'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            if (_error != null) FormError(_error),
            TextInput(t('Item'), _desc, key: const Key('line-desc')),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextInput(
                    t('Quantity'),
                    _qty,
                    key: const Key('line-qty'),
                    keyboard: moneyKeyboard,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceInput<String>(t('Unit'), it.unit, [
                    for (final u in units) (u, u),
                  ], onChanged: (u) => setState(() => it.unit = u ?? it.unit)),
                ),
              ],
            ),
            if (widget.withPrices) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextInput(
                      t('Price before tax'),
                      _price,
                      key: const Key('line-price'),
                      keyboard: moneyKeyboard,
                      prefix: '₹ ',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceInput<double>(
                      t('GST'),
                      it.gstRate,
                      [
                        for (final g in {...gstSlabs, it.gstRate})
                          (g, '${plainNumber(g)}%'),
                      ],
                      onChanged: (g) =>
                          setState(() => it.gstRate = g ?? it.gstRate),
                    ),
                  ),
                ],
              ),
              if (widget.withDiscount) ...[
                const SizedBox(height: 12),
                TextInput(t('Discount %'), _disc, keyboard: moneyKeyboard),
              ],
            ],
            const SizedBox(height: 12),
            TextInput(t('HSN or SAC code'), _hsn, keyboard: TextInputType.text),
            if (widget.withBatch) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextInput(t('Batch'), _batch)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DateInput(
                      t('Expiry'),
                      it.expiryDate,
                      allowEmpty: true,
                      onChanged: (d) => setState(() => it.expiryDate = d),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('line-done'),
              onPressed: _save,
              child: Text(widget.isNew ? t('Add') : t('Done')),
            ),
            if (!widget.isNew) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.pop(context, LineRemoved()),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                ),
                label: Text(
                  t('Remove this item'),
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The items on a document being made: tap a line to change it, add from
/// the shop's list or type one in.
class LineItemsEditor extends StatelessWidget {
  const LineItemsEditor({
    super.key,
    required this.items,
    required this.onChanged,
    this.buying = false,
    this.withPrices = true,
    this.withDiscount = true,
    this.withBatch = false,
    this.allowAdd = true,
    this.title,
  });

  final List<LineItem> items;
  final VoidCallback onChanged;
  final bool buying;
  final bool withPrices;
  final bool withDiscount;
  final bool withBatch;
  final bool allowAdd;
  final String? title;

  Future<void> _fromList(BuildContext context) async {
    final p = await pickProduct(context, buying: buying);
    if (p == null || !context.mounted) return;
    final id = int.tryParse('${p['id']}');
    for (final l in items) {
      if (id != null && l.productId == id) {
        l.quantity += 1;
        onChanged();
        return;
      }
    }
    final line = LineItem.fromProduct(p, buying: buying);
    if (withBatch) {
      final edit = await editLine(
        context,
        line,
        withPrices: withPrices,
        withDiscount: withDiscount,
        withBatch: true,
        isNew: true,
      );
      if (edit is! LineChanged) return;
      items.add(edit.item);
    } else {
      items.add(line);
    }
    onChanged();
  }

  Future<void> _typed(BuildContext context) async {
    final edit = await editLine(
      context,
      LineItem(gstRate: withPrices ? 18 : 0),
      withPrices: withPrices,
      withDiscount: withDiscount,
      withBatch: withBatch,
      isNew: true,
    );
    if (edit is LineChanged) {
      items.add(edit.item);
      onChanged();
    }
  }

  Future<void> _edit(BuildContext context, int i) async {
    final edit = await editLine(
      context,
      items[i],
      withPrices: withPrices,
      withDiscount: withDiscount,
      withBatch: withBatch,
    );
    if (edit is LineChanged) {
      items[i] = edit.item;
      onChanged();
    } else if (edit is LineRemoved) {
      items.removeAt(i);
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) => FormSection(
    title: title ?? t('Items'),
    children: [
      if (items.isEmpty)
        Text(
          t('No items yet.'),
          style: const TextStyle(color: AppColors.muted),
        ),
      for (var i = 0; i < items.length; i++)
        InkWell(
          key: Key('line-$i'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _edit(context, i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items[i].description,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        withPrices
                            ? '${plainNumber(items[i].quantity)} ${items[i].unit}'
                                  ' × ${inr(items[i].unitPrice)}'
                                  ' · GST ${plainNumber(items[i].gstRate)}%'
                                  '${items[i].discountPct > 0 ? ' · −${plainNumber(items[i].discountPct)}%' : ''}'
                            : '${plainNumber(items[i].quantity)} ${items[i].unit}',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (withPrices)
                  Text(
                    inr(items[i].total),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
      if (allowAdd)
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('add-from-list'),
                onPressed: () => _fromList(context),
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(t('From items')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('add-typed'),
                onPressed: () => _typed(context),
                icon: const Icon(Icons.edit_note_rounded),
                label: Text(t('Type one')),
              ),
            ),
          ],
        ),
    ],
  );
}

/// Subtotal, discount, GST and total for a document.
class TotalsBlock extends StatelessWidget {
  const TotalsBlock(this.totals, {super.key, this.estimate = true});

  final DocTotals totals;
  final bool estimate;

  @override
  Widget build(BuildContext context) => FormSection(
    children: [
      Column(
        children: [
          InfoRow(t('Subtotal'), inr(totals.subtotal)),
          if (totals.discount > 0)
            InfoRow(t('Discount'), '− ${inr(totals.discount)}'),
          InfoRow(t('GST'), inr(totals.tax)),
          const Divider(),
          InfoRow(t('Total'), inr(totals.total), bold: true),
          if (estimate)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t('The server works out the final GST split and round-off.'),
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    ],
  );
}

/// Saved line items and totals on a detail screen.
class ItemsCard extends StatelessWidget {
  const ItemsCard(this.items, {super.key, this.withPrices = true});

  final List<Map<String, dynamic>> items;
  final bool withPrices;

  @override
  Widget build(BuildContext context) => FormSection(
    title: t('Items'),
    children: [
      for (final it in items)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${it['description'] ?? it['product_name'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    withPrices
                        ? '${plainNumber(toNum(it['quantity']))} ${it['unit'] ?? ''}'
                              ' × ${inr(it['unit_price'])}'
                              '${toNum(it['gst_rate']) > 0 ? ' · GST ${plainNumber(toNum(it['gst_rate']))}%' : ''}'
                        : '${plainNumber(toNum(it['quantity']))} ${it['unit'] ?? ''}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (withPrices)
              Text(
                inr(
                  it['total'] ??
                      toNum(it['quantity']) * toNum(it['unit_price']),
                ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
    ],
  );
}
