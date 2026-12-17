import 'format.dart';

/// One product line in a new bill. Prices follow the web counter's rules,
/// and the server recalculates GST, discount and round-off on save.
class CartLine {
  CartLine(this.product, {this.quantity = 1, this.loose = false});

  /// A line for something that isn't in the item list: the cashier types
  /// its name and the amount the customer pays (GST included).
  factory CartLine.loose({
    required String name,
    required double amount,
    double gstRate = 0,
  }) => CartLine({
    'id': null,
    'name': name,
    'price': amount,
    'gst_rate': gstRate,
    'price_includes_tax': 1,
    'unit': 'Nos',
  }, loose: true);

  final Map<String, dynamic> product;
  double quantity;

  /// True for an item typed in at the counter; it has no product and no stock.
  final bool loose;

  /// A price typed at the counter, in the same terms as the item's own
  /// price (with GST when the item's price includes GST). Null keeps the
  /// item's price.
  double? priceOverride;

  int get productId => loose ? 0 : int.tryParse('${product['id']}') ?? 0;
  String get name => '${product['name'] ?? 'Item'}';
  String get unit => '${product['unit'] ?? 'Nos'}';
  double get gstRate => toNum(product['gst_rate']);
  bool get priceIncludesTax => toNum(product['price_includes_tax']) > 0;

  /// The price the customer sees for one unit, as typed on the item.
  double get shownPrice => priceOverride ?? toNum(product['price']);
  double get listPrice => toNum(product['price']);
  bool get priceChanged =>
      priceOverride != null && (priceOverride! - listPrice).abs() >= 0.005;

  /// Price before tax, as the web counter sends it.
  double get unitPrice {
    final raw = shownPrice;
    if (priceIncludesTax && gstRate > 0) {
      return (raw / (1 + gstRate / 100) * 100).roundToDouble() / 100;
    }
    return raw;
  }

  /// The item's own discount. A typed price replaces it, because the
  /// cashier already agreed the price with the customer.
  double get discountPct {
    if (priceOverride != null) return 0;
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
    'product_id': loose ? null : productId,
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

  /// Money off the whole bill, in rupees the customer pays (GST included).
  double discount = 0;

  CartLine? lineFor(int productId) {
    for (final l in lines) {
      if (!l.loose && l.productId == productId) return l;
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

  void addLoose(String name, double amount, {double gstRate = 0}) =>
      lines.add(CartLine.loose(name: name, amount: amount, gstRate: gstRate));

  void remove(int productId) {
    final line = lineFor(productId);
    if (line == null) return;
    line.quantity -= 1;
    if (line.quantity <= 0) lines.remove(line);
    _fitDiscount();
  }

  /// Sets a line's quantity; zero or less takes the line off the bill.
  void setQuantity(CartLine line, double qty) {
    if (qty <= 0) {
      lines.remove(line);
    } else {
      line.quantity = qty;
    }
    _fitDiscount();
  }

  void removeLine(CartLine line) {
    lines.remove(line);
    _fitDiscount();
  }

  void clear() {
    lines.clear();
    discount = 0;
  }

  /// A discount can't be more than the bill.
  void _fitDiscount() {
    if (lines.isEmpty) discount = 0;
    if (discount > grossTotal) discount = grossTotal;
  }

  bool get isEmpty => lines.isEmpty;
  double get itemCount => lines.fold(0, (s, l) => s + l.quantity);

  double get _taxable => lines.fold(0.0, (s, l) => s + l.taxable);
  double get _lineTax => lines.fold(0.0, (s, l) => s + l.tax);

  /// The bill before the bill discount, GST included.
  double get grossTotal => _taxable + _lineTax;

  /// The bill discount before GST, as the server takes it. Taking it off
  /// the amount before GST also lowers the GST, so the customer's total
  /// goes down by about [discount].
  double get discountBeforeTax {
    if (discount <= 0 || grossTotal <= 0) return 0;
    return (discount * _taxable / grossTotal * 100).roundToDouble() / 100;
  }

  double get _share =>
      _taxable > 0 ? (_taxable - discountBeforeTax) / _taxable : 1;

  double get tax => _lineTax * _share;

  /// Estimate shown while billing; the server's figure is final.
  double get total => ((_taxable - discountBeforeTax) + tax).roundToDouble();

  List<Map<String, dynamic>> toItems() => lines.map((l) => l.toItem()).toList();
}

/// A bill being made at the counter. Several can be open, so one customer
/// can wait while the next is served.
class BillTicket {
  BillTicket(this.number);

  final int number;
  final Cart cart = Cart();
  Map<String, dynamic>? client;
}
