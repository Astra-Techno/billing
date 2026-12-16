import 'format.dart';

/// One product line in a new bill. Prices follow the web counter's rules,
/// and the server recalculates GST, discount and round-off on save.
class CartLine {
  CartLine(this.product, {this.quantity = 1});

  final Map<String, dynamic> product;
  double quantity;

  int get productId => int.tryParse('${product['id']}') ?? 0;
  String get name => '${product['name'] ?? 'Item'}';
  String get unit => '${product['unit'] ?? 'Nos'}';
  double get gstRate => toNum(product['gst_rate']);
  bool get priceIncludesTax => toNum(product['price_includes_tax']) > 0;

  /// Price before tax, as the web counter sends it.
  double get unitPrice {
    final raw = toNum(product['price']);
    if (priceIncludesTax && gstRate > 0) {
      return (raw / (1 + gstRate / 100) * 100).roundToDouble() / 100;
    }
    return raw;
  }

  double get discountPct {
    final dv = toNum(product['discount_value']);
    if (dv <= 0) return 0;
    if (product['discount_type'] == 'amount') {
      return unitPrice > 0
          ? (dv / unitPrice * 100 * 100).roundToDouble() / 100
          : 0;
    }
    return dv;
  }

  double get taxable => unitPrice * quantity * (1 - discountPct / 100);
  double get tax => taxable * gstRate / 100;
  double get total => taxable + tax;

  Map<String, dynamic> toItem() => {
    'product_id': productId,
    'description': name,
    'unit': unit,
    'quantity': quantity,
    'unit_price': unitPrice,
    'gst_rate': gstRate,
    'discount_pct': discountPct,
  };
}

class Cart {
  final List<CartLine> lines = [];

  CartLine? lineFor(int productId) {
    for (final l in lines) {
      if (l.productId == productId) return l;
    }
    return null;
  }

  double qtyOf(int productId) => lineFor(productId)?.quantity ?? 0;

  void add(Map<String, dynamic> product) {
    final id = int.tryParse('${product['id']}') ?? 0;
    final line = lineFor(id);
    if (line != null) {
      line.quantity += 1;
    } else {
      lines.add(CartLine(product));
    }
  }

  void remove(int productId) {
    final line = lineFor(productId);
    if (line == null) return;
    line.quantity -= 1;
    if (line.quantity <= 0) lines.remove(line);
  }

  void clear() => lines.clear();

  bool get isEmpty => lines.isEmpty;
  double get itemCount => lines.fold(0, (s, l) => s + l.quantity);
  double get tax => lines.fold(0, (s, l) => s + l.tax);

  /// Estimate shown while billing; the server's figure is final.
  double get total =>
      (lines.fold<double>(0, (s, l) => s + l.total)).roundToDouble();

  List<Map<String, dynamic>> toItems() => lines.map((l) => l.toItem()).toList();
}
