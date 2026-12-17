import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/cart_quote.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/cart/cart_screen.dart';
import 'package:wex_app/ui/buttons.dart';
import 'package:wex_app/ui/qty_stepper.dart';

import 'support/harness.dart';

void main() {
  testWidgets('cart enables checkout after correcting unavailable quantity',
      (t) async {
    useSmallPhoneWithKeyboard(t, keyboard: 0);
    await pumpScreen(t, const CartScreen(), overrides: [
      shopProvider.overrideWith((ref) async => throw StateError('offline')),
      accessoriesProvider.overrideWith((ref) async => const []),
      promotionsProvider.overrideWith((ref, placement) async => const []),
      cartQuoteProvider.overrideWith((ref, args) async {
        if (args.items.isEmpty) return null;
        final qty = args.items.single.quantity;
        return CartQuote(
            subtotal: qty * 100,
            discount: 0,
            deliveryFee: 0,
            total: qty * 100,
            unavailableProductIds: {if (qty > 1) 1});
      }),
    ], prefs: {
      'wex_cart_items': jsonEncode([
        {
          'product_id': 1,
          'name': 'Laptop',
          'slug': 'laptop',
          'price_sdg': 100,
          'quantity': 2
        }
      ]),
    });
    await t.pumpAndSettle();
    expect(find.text(Ar.quantityUnavailable), findsOneWidget);
    expect(
        t.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed, isNull);
    t.widget<QtyStepper>(find.byType(QtyStepper)).onDec();
    await t.pumpAndSettle();
    expect(find.text(Ar.quantityUnavailable), findsNothing);
    expect(t.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNotNull);
  });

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

  test('offline delivery estimate matches the API rounding fixture', () {
    final shop =
        Shop.fromJson({'price_rounding_step': 100}).withConfig(lockHours: 4);
    final totals = CartTotals.resolve(
        localSubtotal: 111000,
        discountPercent: 3,
        priceRoundingStep: shop.priceRoundingStep,
        localFee: 5000);
    expect((totals.discount, totals.total), (3300, 112700));
    expect(Shop.fromJson({}).priceRoundingStep, 1);
  });

  test('QuoteArgs equality ignores identity', () {
    const a = QuoteArgs([(productId: 1, quantity: 2)]);
    const b = QuoteArgs([(productId: 1, quantity: 2)]);
    const c = QuoteArgs([(productId: 1, quantity: 3)]);
    expect(a == b, isTrue);
    expect(a == c, isFalse);
  });
}
