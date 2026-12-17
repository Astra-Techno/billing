import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cart.dart';
import '../core/format.dart';
import '../core/strings.dart';
import '../theme.dart';

String qtyText(double q) => q.toStringAsFixed(q == q.roundToDouble() ? 0 : 2);

double? _number(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', ''));
  return v == null || v.isNaN || v.isInfinite ? null : v;
}

final _decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// The bill as it stands, opened from the charge bar: change a quantity or
/// price, take a line off, add an item that isn't in the list, or give a
/// discount on the whole bill, all before Charge.
Future<void> showBillSheet(
  BuildContext context,
  Cart cart, {
  required VoidCallback onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _BillSheet(cart: cart, onChanged: onChanged),
);

/// Asks for an item that isn't in the list and adds it to [cart].
Future<bool> addLooseItem(BuildContext context, Cart cart) async {
  final added = await showDialog<CartLine>(
    context: context,
    builder: (_) => const _LooseItemDialog(),
  );
  if (added == null) return false;
  cart.lines.add(added);
  return true;
}

class _BillSheet extends StatefulWidget {
  const _BillSheet({required this.cart, required this.onChanged});

  final Cart cart;
  final VoidCallback onChanged;

  @override
  State<_BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<_BillSheet> {
  Cart get cart => widget.cart;

  void _changed() {
    setState(() {});
    widget.onChanged();
    if (cart.isEmpty) Navigator.of(context).pop();
  }

  Future<void> _edit(CartLine line) async {
    final result = await showDialog<_LineEdit>(
      context: context,
      builder: (_) => _EditLineDialog(line: line),
    );
    if (result == null) return;
    if (result.remove) {
      cart.removeLine(line);
    } else {
      final price = result.price;
      if (price != null) {
        if (line.loose) {
          // A typed-in item has no list price, so the new price is its price.
          line.product['price'] = price;
        } else {
          line.priceOverride = (price - line.listPrice).abs() < 0.005
              ? null
              : price;
        }
      }
      cart.setQuantity(line, result.quantity);
    }
    _changed();
  }

  Future<void> _addLoose() async {
    if (await addLooseItem(context, cart)) _changed();
  }

  Future<void> _discount() async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) =>
          _DiscountDialog(current: cart.discount, max: cart.grossTotal),
    );
    if (value == null) return;
    cart.discount = value.clamp(0, cart.grossTotal).toDouble();
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                t('Your bill'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                t('Tap a line to change it.'),
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final line in cart.lines)
                    ListTile(
                      key: ValueKey(line),
                      onTap: () => _edit(line),
                      title: Text(
                        line.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${qtyText(line.quantity)} × ${inr(line.shownPrice)}'
                        '${line.priceChanged ? ' · ${t('price changed')}' : ''}'
                        '${line.loose ? ' · ${t('not in list')}' : ''}',
                      ),
                      trailing: Text(
                        inr(line.total),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: OutlinedButton.icon(
                key: const Key('add-loose-item'),
                onPressed: _addLoose,
                icon: const Icon(Icons.add_rounded),
                label: Text(t('Item not in the list')),
              ),
            ),
            const Divider(height: 24),
            ListTile(
              key: const Key('bill-discount'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              onTap: _discount,
              leading: const Icon(
                Icons.local_offer_outlined,
                color: AppColors.primary,
              ),
              title: Text(t('Discount on bill')),
              trailing: Text(
                cart.discount > 0 ? '− ${inr(cart.discount)}' : t('Add'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: cart.discount > 0
                      ? AppColors.success
                      : AppColors.primary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t('To pay'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    inr(cart.total),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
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

class _LineEdit {
  const _LineEdit({required this.quantity, this.price, this.remove = false});

  final double quantity;
  final double? price;
  final bool remove;
}

class _EditLineDialog extends StatefulWidget {
  const _EditLineDialog({required this.line});

  final CartLine line;

  @override
  State<_EditLineDialog> createState() => _EditLineDialogState();
}

class _EditLineDialogState extends State<_EditLineDialog> {
  late final _qty = TextEditingController(text: qtyText(widget.line.quantity));
  late final _price = TextEditingController(
    text: _plain(widget.line.shownPrice),
  );
  String? _error;

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    final q = _number(_qty.text);
    final p = _number(_price.text);
    if (q == null || q < 0) {
      setState(() => _error = t('Type a quantity, like 2 or 0.5.'));
      return;
    }
    if (p == null || p < 0) {
      setState(() => _error = t('Type a price, like 45.'));
      return;
    }
    Navigator.of(context).pop(_LineEdit(quantity: q, price: p));
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    return AlertDialog(
      title: Text(line.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('edit-qty'),
            controller: _qty,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: _decimal,
            decoration: InputDecoration(
              labelText: t('Quantity'),
              suffixText: line.unit,
              helperText: t('0 takes it off the bill'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('edit-price'),
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: _decimal,
            decoration: InputDecoration(
              labelText: t('Price each'),
              prefixText: '₹ ',
              helperText: line.gstRate > 0
                  ? (line.priceIncludesTax
                        ? t('Includes {rate}% GST', {
                            'rate': qtyText(line.gstRate),
                          })
                        : t('{rate}% GST is added', {
                            'rate': qtyText(line.gstRate),
                          }))
                  : null,
            ),
            onSubmitted: (_) => _save(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: () =>
              Navigator.of(context)
                  .pop(const _LineEdit(quantity: 0, remove: true)),
          child: Text(t('Remove')),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _save,
          child: Text(t('Save')),
        ),
      ],
    );
  }
}

class _LooseItemDialog extends StatefulWidget {
  const _LooseItemDialog();

  @override
  State<_LooseItemDialog> createState() => _LooseItemDialogState();
}

class _LooseItemDialogState extends State<_LooseItemDialog> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  double _gst = 0;
  String? _error;

  static const _rates = [0.0, 5.0, 12.0, 18.0, 28.0];

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _add() {
    final amount = _number(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = t('Type the amount, like 120.'));
      return;
    }
    final name = _name.text.trim().isEmpty
        ? t('Loose item')
        : _name.text.trim();
    Navigator.of(context)
        .pop(CartLine.loose(name: name, amount: amount, gstRate: _gst));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('Item not in the list')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('loose-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: t('Name'),
                hintText: t('Loose item'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('loose-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: _decimal,
              decoration: InputDecoration(
                labelText: t('Amount'),
                prefixText: '₹ ',
                helperText: t('What the customer pays, GST included'),
              ),
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 12),
            Text(t('GST'), style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final r in _rates)
                  ChoiceChip(
                    label: Text('${qtyText(r)}%'),
                    selected: _gst == r,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _gst = r),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('Cancel')),
        ),
        FilledButton(
          key: const Key('loose-add'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _add,
          child: Text(t('Add to bill')),
        ),
      ],
    );
  }
}

class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog({required this.current, required this.max});

  final double current;
  final double max;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<_DiscountDialog> {
  late final _amount = TextEditingController(
    text: widget.current > 0 ? widget.current.toStringAsFixed(0) : '',
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final text = _amount.text.trim();
    final v = text.isEmpty ? 0.0 : _number(text);
    if (v == null || v < 0) {
      setState(() => _error = t('Type the amount, like 20.'));
      return;
    }
    if (v > widget.max) {
      setState(
        () => _error = t('The discount can be up to {amount}.', {
          'amount': inr(widget.max),
        }),
      );
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('Discount on bill')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('discount-amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: _decimal,
            decoration: InputDecoration(
              labelText: t('Amount off'),
              prefixText: '₹ ',
              helperText: t('Taken off the total the customer pays'),
            ),
            onSubmitted: (_) => _save(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
        ],
      ),
      actions: [
        if (widget.current > 0)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(0.0),
            child: Text(t('Remove')),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('Cancel')),
        ),
        FilledButton(
          key: const Key('discount-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _save,
          child: Text(t('Save')),
        ),
      ],
    );
  }
}
