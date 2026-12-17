import 'package:ai_billing/core/cart.dart';
import 'package:ai_billing/core/format.dart';
import 'package:ai_billing/screens/more_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('inr', () {
    test('uses Indian grouping and drops zero paise', () {
      expect(inr(123456), '₹1,23,456');
      expect(inr('1728'), '₹1,728');
      expect(inr(99.5), '₹99.50');
      expect(inr(null), '₹0');
    });
  });

  group('Cart', () {
    Map<String, dynamic> product(
      int id, {
      num price = 100,
      num gst = 0,
      int incl = 0,
    }) => {
      'id': id,
      'name': 'Item $id',
      'unit': 'Nos',
      'price': price,
      'gst_rate': gst,
      'price_includes_tax': incl,
    };

    test('an item not in the list is sent without a product', () {
      final cart = Cart()..addLoose('Carry bag', 118, gstRate: 18);
      final line = cart.lines.single;
      expect(line.loose, isTrue);
      expect(line.unitPrice, 100);
      expect(line.total, closeTo(118, 0.01));
      expect(line.toItem()['product_id'], isNull);
      expect(line.toItem()['description'], 'Carry bag');
      // Adding a listed item never merges into the loose line.
      cart.add(product(1));
      expect(cart.lines.length, 2);
    });

    test('a typed price replaces the item price and its discount', () {
      final cart = Cart()
        ..add({
          ...product(1, price: 105, gst: 5, incl: 1),
          'discount_value': 10,
          'discount_type': 'percent',
        });
      final line = cart.lines.single;
      expect(line.discountPct, 10);
      line.priceOverride = 84;
      expect(line.priceChanged, isTrue);
      expect(line.unitPrice, 80);
      expect(line.discountPct, 0);
      expect(cart.total, 84);
    });

    test('a typed quantity of 0 takes the line off', () {
      final cart = Cart()..add(product(1));
      cart.setQuantity(cart.lines.single, 2.5);
      expect(cart.total, 250);
      cart.setQuantity(cart.lines.single, 0);
      expect(cart.isEmpty, isTrue);
    });

    test('a bill discount comes off the total and is sent before GST', () {
      final cart = Cart()
        ..add(product(1, price: 105, gst: 5, incl: 1))
        ..add(product(2, price: 105, gst: 5, incl: 1));
      expect(cart.total, 210);
      cart.discount = 21;
      expect(cart.discountBeforeTax, 20);
      expect(cart.tax, closeTo(9, 0.001));
      expect(cart.total, 189);
      // Taking lines off never leaves a discount bigger than the bill.
      cart.removeLine(cart.lines.first);
      cart.discount = 500;
      cart.setQuantity(cart.lines.single, 1);
      expect(cart.discount, closeTo(105, 0.01));
      cart.removeLine(cart.lines.single);
      expect(cart.discount, 0);
    });

    test('adds, steps and removes lines', () {
      final cart = Cart();
      cart.add(product(1));
      cart.add(product(1));
      cart.add(product(2, price: 50));
      expect(cart.qtyOf(1), 2);
      expect(cart.itemCount, 3);
      expect(cart.total, 250);
      cart.remove(1);
      cart.remove(1);
      expect(cart.qtyOf(1), 0);
      expect(cart.lines.length, 1);
    });

    test('takes tax out of tax-inclusive prices like the web counter', () {
      final cart = Cart()..add(product(1, price: 118, gst: 18, incl: 1));
      final item = cart.toItems().single;
      expect(item['unit_price'], 100);
      expect(item['gst_rate'], 18);
      expect(cart.total, 118);
    });

    test('turns an amount discount into a percent', () {
      final cart = Cart()
        ..add({
          ...product(1, price: 200),
          'discount_type': 'amount',
          'discount_value': 20,
        });
      expect(cart.toItems().single['discount_pct'], 10);
      expect(cart.total, 180);
    });
  });

  test('web app address sits beside the API', () {
    expect(
      MoreScreen.webAppFor('https://billing.cloudkart24.com/api').toString(),
      'https://billing.cloudkart24.com/',
    );
    expect(
      MoreScreen.webAppFor('http://localhost/billing/api/').toString(),
      'http://localhost/billing/',
    );
  });
}
