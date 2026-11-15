import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tests_jisoo/utils/cart_calculator.dart';

void main() {
  group('CartCalculator Tests', () {
    test('Add item increases subtotal accurately', () {
      final cart = CartCalculator();

      cart.addItem(10.0);
      cart.addItem(5.0, quantity: 2);

      expect(cart.subtotal, 20.0);
    });

    test('Calculate total computes tax and discount', () {
      final cart = CartCalculator();

      cart.addItem(100.0);

      final total = cart.calculateTotal(discount: 10.0);

      expect(total, 97.2);
    });

    test('Clear cart resets subtotal to 0.0', () {
      final cart = CartCalculator();

      cart.addItem(50.0);

      cart.clearCart();

      expect(cart.subtotal, 0.0);
    });

    test('Negative price throws ArgumentError', () {
      final cart = CartCalculator();

      expect(() => cart.addItem(-5.0), throwsArgumentError);
    });
  });
}
