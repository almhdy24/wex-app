import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/data/models/cart_quote.dart';

void main() {
  test('quote JSON parses totals and unavailable lines', () {
    final q = CartQuote.fromJson({
      'subtotal_sdg': 1000000,
      'discount_sdg': 30000,
      'delivery_fee_sdg': 5000,
      'total_sdg': 975000,
      'items': [
        {'product_id': 1, 'available': true},
        {'product_id': 2, 'available': false},
      ],
    });
    expect(q.total, 975000);
    expect(q.unavailableProductIds, {2});
  });

  test('server quote wins over the local estimate', () {
    const q = CartQuote(subtotal: 100, discount: 3, deliveryFee: 0, total: 97);
    final t = CartTotals.resolve(
        localSubtotal: 99, discountPercent: 50, localFee: 9, quote: q);
    expect(t.total, 97);
    expect(t.fromServer, isTrue);
  });

  test('local estimate when no quote', () {
    final t = CartTotals.resolve(
        localSubtotal: 1000, discountPercent: 3, localFee: 50, quote: null);
    expect((t.subtotal, t.discount, t.deliveryFee, t.total, t.fromServer),
        (1000, 30, 50, 1020, false));
  });

  test('QuoteArgs equality ignores identity', () {
    const a = QuoteArgs([(productId: 1, quantity: 2)]);
    const b = QuoteArgs([(productId: 1, quantity: 2)]);
    const c = QuoteArgs([(productId: 1, quantity: 3)]);
    expect(a == b, isTrue);
    expect(a == c, isFalse);
  });
}
