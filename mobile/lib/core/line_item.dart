import 'format.dart';

/// One line on an office document (invoice, quote, credit note, challan,
/// purchase bill, order or return). Every document on the server takes the
/// same item fields, so one class serves them all. Prices are before tax.
class LineItem {
  LineItem({
    this.productId,
    this.description = '',
    this.hsnSac = '',
    this.unit = 'Nos',
    this.quantity = 1,
    this.unitPrice = 0,
    this.gstRate = 0,
    this.discountPct = 0,
    this.batchNo = '',
    this.expiryDate = '',
  });

  int? productId;
  String description;
  String hsnSac;
  String unit;
  double quantity;
  double unitPrice;
  double gstRate;
  double discountPct;
  String batchNo;
  String expiryDate;

  /// A line from a saved document's items, as `list/X:items` sends them.
  factory LineItem.fromRow(Map<String, dynamic> r) => LineItem(
    productId: int.tryParse('${r['product_id'] ?? ''}'),
    description: '${r['description'] ?? r['product_name'] ?? ''}',
    hsnSac: '${r['hsn_sac'] ?? ''}',
    unit: '${r['unit'] ?? 'Nos'}',
    quantity: toNum(r['quantity']),
    unitPrice: toNum(r['unit_price']),
    gstRate: toNum(r['gst_rate']),
    discountPct: toNum(r['discount_pct']),
    batchNo: '${r['batch_no'] ?? ''}',
    expiryDate: '${r['expiry_date'] ?? ''}',
  );

  /// A line for an item from the shop's list. Selling prices that include
  /// GST are turned into the price before tax, as the web form does.
  /// [buying] uses the purchase price instead of the selling price.
  factory LineItem.fromProduct(Map<String, dynamic> p, {bool buying = false}) {
    final gst = toNum(p['gst_rate']);
    final cost = toNum(p['purchase_price']);
    final useCost = buying && cost > 0;
    var price = useCost ? cost : toNum(p['price']);
    // A purchase price is kept before tax; a selling price may include it.
    if (!useCost && toNum(p['price_includes_tax']) > 0 && gst > 0) {
      price = (price / (1 + gst / 100) * 100).roundToDouble() / 100;
    }
    return LineItem(
      productId: int.tryParse('${p['id'] ?? ''}'),
      description: '${p['name'] ?? ''}',
      hsnSac: '${p['hsn_sac'] ?? ''}',
      unit: '${p['unit'] ?? 'Nos'}'.isEmpty ? 'Nos' : '${p['unit']}',
      unitPrice: price,
      gstRate: gst,
    );
  }

  LineItem copy() => LineItem(
    productId: productId,
    description: description,
    hsnSac: hsnSac,
    unit: unit,
    quantity: quantity,
    unitPrice: unitPrice,
    gstRate: gstRate,
    discountPct: discountPct,
    batchNo: batchNo,
    expiryDate: expiryDate,
  );

  double get taxable => quantity * unitPrice * (1 - discountPct / 100);
  double get tax => taxable * gstRate / 100;
  double get total => taxable + tax;

  /// The item as the server's create and update tasks take it.
  Map<String, dynamic> toJson({bool withBatch = false}) => {
    'product_id': ?productId,
    'description': description.trim(),
    'hsn_sac': hsnSac.trim(),
    'unit': unit,
    'quantity': quantity,
    'unit_price': unitPrice,
    'gst_rate': gstRate,
    'discount_pct': discountPct,
    if (withBatch && batchNo.trim().isNotEmpty) 'batch_no': batchNo.trim(),
    if (withBatch && expiryDate.isNotEmpty) 'expiry_date': expiryDate,
  };
}

/// Totals shown while a document is being made. The server works out the
/// final GST split, discount and round-off when it saves.
class DocTotals {
  DocTotals(
    List<LineItem> items, {
    String discountType = 'percent',
    double discountValue = 0,
    bool roundOff = true,
  }) {
    subtotal = items.fold(0, (s, l) => s + l.taxable);
    final lineTax = items.fold<double>(0, (s, l) => s + l.tax);
    discount = discountType == 'percent'
        ? subtotal * discountValue.clamp(0, 100) / 100
        : discountValue.clamp(0, subtotal).toDouble();
    // A document discount lowers the taxable value, so tax falls with it.
    tax = subtotal > 0 && discount > 0
        ? lineTax * (1 - discount / subtotal)
        : lineTax;
    final exact = subtotal - discount + tax;
    total = roundOff ? exact.roundToDouble() : exact;
  }

  late final double subtotal;
  late final double tax;
  late final double discount;
  late final double total;
}

/// Units the web forms offer, plus any the shop's items use.
const defaultUnits = [
  'Nos',
  'Pcs',
  'Packet',
  'Box',
  'Bag',
  'Bottle',
  'Can',
  'Carton',
  'Tin',
  'Dozen',
  'Kg',
  'Gram',
  'Ltr',
  'Ml',
  'Mtr',
  'Feet',
  'Inch',
  'Cm',
  'Sq.ft',
  'Sq.mtr',
  'Set',
  'Pair',
  'Roll',
  'Bundle',
  'Sheet',
  'Hrs',
  'Day',
  'Month',
  'Year',
];

/// GST slabs offered for a typed-in line.
const gstSlabs = [0.0, 3.0, 5.0, 12.0, 18.0, 28.0];
