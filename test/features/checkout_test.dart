import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/cart_quote.dart';
import 'package:wex_app/data/models/catalog_meta.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/data/repositories/cart_repository.dart';
import 'package:wex_app/data/repositories/order_repository.dart';
import 'package:wex_app/features/cart/cart_controller.dart';
import 'package:wex_app/features/checkout/domain/checkout_rules.dart';
import 'package:wex_app/features/checkout/domain/idempotency_attempt.dart';
import 'package:wex_app/features/checkout/presentation/checkout_controller.dart';
import 'package:wex_app/features/checkout/presentation/checkout_screen.dart';
import 'package:wex_app/ui/buttons.dart';

import '../support/harness.dart';

const _req = OrderRequest(
    orderType: 'pickup',
    items: [(productId: 1, quantity: 2)],
    contactPhone: '0912345678');

void main() {
  group('failure mapping for coupon and idempotency errors', () {
    test('coupon problems arrive as error.fields.coupon_code', () {
      final f = failureFromResponse(422, {
        'success': false,
        'error': {
          'code': 'VALIDATION_FAILED',
          'message': 'راجع الحقول',
          'fields': {'coupon_code': 'انتهت صلاحية الكوبون'},
          'request_id': 'r1'
        }
      });
      expect(f, isA<ValidationFailure>());
      expect(f.fieldError('coupon_code'), 'انتهت صلاحية الكوبون');
      expect(f.requestId, 'r1');
    });

    test('legacy envelope with errors.coupon_code is understood too', () {
      final f = failureFromResponse(422, {
        'success': false,
        'message': 'x',
        'errors': {'coupon_code': 'غير صالح'}
      });
      expect(f.fieldError('coupon_code'), 'غير صالح');
    });

    test('IDEMPOTENCY_KEY_REUSED is its own failure with copy', () {
      final f = failureFromResponse(409, {
        'success': false,
        'error': {'code': 'IDEMPOTENCY_KEY_REUSED', 'message': ''}
      });
      expect(f, isA<IdempotencyKeyReusedFailure>());
      expect(f.message, Ar.failIdempotency);
      expect(f.statusCode, 409);
    });

    test('open orders limit is a 409 conflict recognised by its message', () {
      final f = failureFromResponse(409, {
        'success': false,
        'error': {
          'code': 'CONFLICT',
          'message':
              'لديك عدد كبير من الطلبات غير المكتملة. أكمل الدفع أو ألغِ بعضها أولاً.'
        }
      });
      expect(isOpenOrdersLimit(f), isTrue);
      expect(isOpenOrdersLimit(const ConflictFailure('نفد المخزون')), isFalse);
    });
  });

  group('idempotency lifecycle', () {
    int n = 0;
    IdempotencyAttempt make() {
      n = 0;
      return IdempotencyAttempt(generate: () => 'key-${++n}');
    }

    test('generated keys fit the API window [A-Za-z0-9_-]{8,64}', () {
      final k = newIdempotencyKey(Random(1));
      expect(RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(k), isTrue);
      expect(newIdempotencyKey(Random(1)), k);
      expect(newIdempotencyKey(Random(2)), isNot(k));
    });

    test('the same key is kept after network, timeout, 5xx and 429', () {
      final a = make();
      expect(a.begin('p'), 'key-1');
      for (final f in [
        const NetworkFailure(),
        const TimeoutFailure(),
        const ServerFailure('x', statusCode: 500),
        const RateLimitedFailure('x', statusCode: 429),
        const UnknownFailure('r'),
      ]) {
        a.failed(f);
        expect(a.begin('p'), 'key-1', reason: '$f');
      }
    });

    test('the key is kept when the payload was edited after an unknown outcome',
        () {
      final a = make();
      expect(a.begin('p1'), 'key-1');
      a.failed(const NetworkFailure());
      expect(a.begin('p2'), 'key-1');
    });

    test('a definitive 4xx rotates the key', () {
      final a = make();
      a.begin('p');
      a.failed(const ValidationFailure('x', statusCode: 422));
      expect(a.begin('p'), 'key-2');
      a.failed(const ConflictFailure('x', statusCode: 409));
      expect(a.begin('p'), 'key-3');
      a.failed(const NotFoundFailure('x', statusCode: 404));
      expect(a.begin('p'), 'key-4');
    });

    test('success clears the key', () {
      final a = make();
      a.begin('p');
      a.succeeded();
      expect(a.heldKey, isNull);
      expect(a.begin('p'), 'key-2');
    });

    test('reused key blocks the same payload and frees a changed one', () {
      final a = make();
      a.begin('p');
      a.failed(const IdempotencyKeyReusedFailure('x', statusCode: 409));
      expect(a.isBlocked('p'), isTrue);
      expect(a.begin('p'), isNull);
      expect(a.begin('other'), 'key-2');
      expect(a.isBlocked('p'), isFalse);
    });

    test('definitive rejection classification', () {
      expect(
          isDefinitiveRejection(const ValidationFailure('x', statusCode: 422)),
          isTrue);
      expect(
          isDefinitiveRejection(const ForbiddenFailure('x', statusCode: 403)),
          isTrue);
      expect(isDefinitiveRejection(const ServerFailure('x', statusCode: 503)),
          isFalse);
      expect(
          isDefinitiveRejection(const RateLimitedFailure('x', statusCode: 429)),
          isFalse);
      expect(
          isDefinitiveRejection(
              const IdempotencyKeyReusedFailure('x', statusCode: 409)),
          isFalse);
    });
  });

  group('order request', () {
    test('body carries coupon and notes, pickup omits delivery fields', () {
      const r = OrderRequest(
        orderType: 'pickup',
        items: [(productId: 1, quantity: 2)],
        contactPhone: '0912345678',
        customerNotes: 'اتصل قبل الوصول',
        couponCode: 'WELCOME',
        shippingZoneId: 3,
        deliveryAddress: 'x',
      );
      final b = r.toBody();
      expect(b['coupon_code'], 'WELCOME');
      expect(b['customer_notes'], 'اتصل قبل الوصول');
      expect(b.containsKey('shipping_zone_id'), isFalse);
      expect(b['items'], [
        {'product_id': 1, 'quantity': 2}
      ]);
    });

    test('equal payloads share a fingerprint, any change differs', () {
      const a = _req;
      const b = OrderRequest(
          orderType: 'pickup',
          items: [(productId: 1, quantity: 2)],
          contactPhone: '0912345678');
      const c = OrderRequest(
          orderType: 'pickup',
          items: [(productId: 1, quantity: 3)],
          contactPhone: '0912345678');
      expect(a.fingerprint, b.fingerprint);
      expect(a.fingerprint, isNot(c.fingerprint));
    });

    test('notes are trimmed and cut at 500 characters', () {
      expect(normalizeNotes('   '), isNull);
      expect(normalizeNotes('  مرحبا '), 'مرحبا');
      expect(normalizeNotes('أ' * 600)!.runes.length, 500);
    });

    test('coupon codes are upper-cased without spaces', () {
      expect(normalizeCoupon(' wel come1 '), 'WELCOME1');
    });
  });

  group('CheckoutController', () {
    ProviderContainer container(_FakeOrders orders, _FakeCart cart,
        {IdempotencyAttempt? attempt, bool signedIn = true}) {
      final c = ProviderContainer(overrides: [
        orderRepositoryProvider.overrideWithValue(orders),
        cartRepositoryProvider.overrideWithValue(cart),
        authControllerProvider.overrideWith((ref) => FakeAuth(AuthState(
            bootstrapped: true,
            user: signedIn
                ? const User(
                    id: 1, name: 'م', email: 'm@example.com', role: 'customer')
                : null))),
        if (attempt != null)
          idempotencyAttemptProvider.overrideWithValue(attempt),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('a retry after a network failure reuses the key and replays the order',
        () async {
      final orders = _FakeOrders()
        ..script.addAll([const NetworkFailure(), null]);
      final c = container(orders, _FakeCart());
      final ctrl = c.read(checkoutControllerProvider.notifier);
      final first = await ctrl.submit(_req);
      expect(first.failure, isA<NetworkFailure>());
      final second = await ctrl.submit(_req);
      expect(second.ok, isTrue);
      expect(orders.keys.length, 2);
      expect(orders.keys[0], orders.keys[1]);
    });

    test('after a validation error the next attempt gets a fresh key',
        () async {
      final orders = _FakeOrders()
        ..script.addAll([
          const ValidationFailure('x', statusCode: 422, fields: {
            'contact_phone': ['خطأ']
          }),
          null,
        ]);
      final c = container(orders, _FakeCart());
      final ctrl = c.read(checkoutControllerProvider.notifier);
      await ctrl.submit(_req);
      await ctrl.submit(_req);
      expect(orders.keys[0], isNot(orders.keys[1]));
    });

    test('a reused key surfaces a notice and blocks the same payload',
        () async {
      final orders = _FakeOrders()
        ..script.add(const IdempotencyKeyReusedFailure(Ar.failIdempotency,
            statusCode: 409));
      final c = container(orders, _FakeCart());
      final ctrl = c.read(checkoutControllerProvider.notifier);
      final r = await ctrl.submit(_req);
      expect(r.failure, isA<IdempotencyKeyReusedFailure>());
      expect(c.read(checkoutControllerProvider).notice,
          isA<IdempotencyKeyReusedFailure>());
      final again = await ctrl.submit(_req);
      expect(again.failure, isA<IdempotencyKeyReusedFailure>());
      expect(orders.keys.length, 1); // nothing was sent the second time
    });

    test('coupon: signed-in customers use /coupons/validate, field error kept',
        () async {
      final cart = _FakeCart()
        ..validateResult =
            const ApiException(ValidationFailure('x', statusCode: 422, fields: {
          'coupon_code': ['انتهت صلاحية الكوبون']
        }));
      final c = container(_FakeOrders(), cart);
      final ctrl = c.read(checkoutControllerProvider.notifier);
      await ctrl.applyCoupon(
          ' save10 ', const QuoteArgs([(productId: 1, quantity: 1)]));
      expect(cart.validated, ['SAVE10']);
      final s = c.read(checkoutControllerProvider);
      expect(s.coupon, isNull);
      expect(s.couponError, 'انتهت صلاحية الكوبون');
    });

    test('coupon applied shows the discount and goes with the order', () async {
      final cart = _FakeCart()
        ..quoteResult = const CartQuote(
            subtotal: 1000,
            discount: 0,
            deliveryFee: 0,
            total: 900,
            couponDiscount: 100,
            coupon: CouponResult(
                valid: true, code: 'SAVE10', type: 'fixed', discountSdg: 100));
      final orders = _FakeOrders()..script.add(null);
      final c = container(orders, cart);
      final ctrl = c.read(checkoutControllerProvider.notifier);
      await ctrl.applyCoupon(
          'save10', const QuoteArgs([(productId: 1, quantity: 1)]));
      expect(c.read(checkoutControllerProvider).coupon!.discountSdg, 100);
      final r = await ctrl.submit(OrderRequest(
          orderType: 'pickup',
          items: _req.items,
          contactPhone: _req.contactPhone,
          couponCode: 'SAVE10'));
      expect(r.ok, isTrue);
      expect(orders.bodies.single['coupon_code'], 'SAVE10');
      expect(c.read(checkoutControllerProvider).coupon, isNull);
    });

    test('the cart is emptied once the order exists', () async {
      final orders = _FakeOrders()..script.add(null);
      final c = container(orders, _FakeCart());
      c.read(cartControllerProvider.notifier).addListItem(_listItem());
      expect(c.read(cartControllerProvider), isNotEmpty);
      await c.read(checkoutControllerProvider.notifier).submit(_req);
      expect(c.read(cartControllerProvider), isEmpty);
    });

    test('a failed order keeps the cart', () async {
      final orders = _FakeOrders()..script.add(const NetworkFailure());
      final c = container(orders, _FakeCart());
      c.read(cartControllerProvider.notifier).addListItem(_listItem());
      await c.read(checkoutControllerProvider.notifier).submit(_req);
      expect(c.read(cartControllerProvider), hasLength(1));
    });

    test('guests check the coupon through the public quote', () async {
      final cart = _FakeCart()
        ..quoteResult = const CartQuote(
            subtotal: 1000,
            discount: 0,
            deliveryFee: 0,
            total: 1000,
            coupon: CouponResult(
                valid: false, code: 'X', message: 'الكوبون غير صالح'));
      final c = container(_FakeOrders(), cart, signedIn: false);
      await c
          .read(checkoutControllerProvider.notifier)
          .applyCoupon('x', const QuoteArgs([(productId: 1, quantity: 1)]));
      expect(cart.validated, isEmpty);
      expect(cart.quotedWith, ['X']);
      expect(
          c.read(checkoutControllerProvider).couponError, 'الكوبون غير صالح');
    });

    test('an order rejected for its coupon drops it and shows the field error',
        () async {
      final orders = _FakeOrders()
        ..script.add(const ValidationFailure('x', statusCode: 422, fields: {
          'coupon_code': ['هذا الكوبون استُخدم من قبل']
        }));
      final c = container(orders, _FakeCart());
      final ctrl = c.read(checkoutControllerProvider.notifier);
      await ctrl.submit(_req);
      final s = c.read(checkoutControllerProvider);
      expect(s.couponError, 'هذا الكوبون استُخدم من قبل');
      expect(s.coupon, isNull);
    });
  });

  group('checkout screen', () {
    testWidgets('a bad coupon shows its error inline under the field',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      final cart = _FakeCart()
        ..validateResult =
            const ApiException(ValidationFailure('x', statusCode: 422, fields: {
          'coupon_code': ['انتهت صلاحية الكوبون']
        }));
      await pumpScreen(t, const CheckoutScreen(), overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth(const AuthState(
            bootstrapped: true,
            user: User(
                id: 1, name: 'م', email: 'm@example.com', role: 'customer')))),
        shopProvider.overrideWith((ref) async => _shop),
        zonesProvider.overrideWith((ref) async => const <ShippingZone>[]),
        cartQuoteProvider.overrideWith((ref, args) async => null),
        cartRepositoryProvider.overrideWithValue(cart),
      ], prefs: {
        'wex_cart_items': jsonEncode([
          {
            'product_id': 1,
            'slug': 'a',
            'name': 'HP BROPOOK 440 G7',
            'price_sdg': 1474400,
            'quantity': 1,
            'max_qty': 10,
            'condition': 'used_imported'
          }
        ]),
      });
      await t.pump(const Duration(milliseconds: 100));
      // Review step states the returns policy (inspect at receipt, defect refund).
      expect(find.text(Ar.returnNote, skipOffstage: false), findsOneWidget);
      final field = find.widgetWithText(TextField, Ar.couponLabel);
      await t.ensureVisible(field);
      await t.enterText(field, 'old1');
      await t.pump();
      await t.tap(find.widgetWithText(SecondaryButton, Ar.couponApply));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('انتهت صلاحية الكوبون'), findsOneWidget);
      expect(cart.validated, ['OLD1']);
      expect(t.takeException(), isNull);
    });
  });
}

const _shop = Shop(
    name: 'ويكس',
    address: 'أم درمان، الشهداء',
    phone: '0911000000',
    whatsapp: '0912345678',
    workingHours: '',
    shopMapLink: '',
    lockHours: 4,
    appDiscountPercent: 3,
    ordersEnabled: true,
    ordersDisabledMessage: '',
    tickerEnabled: false);

class _FakeOrders extends OrderRepository {
  _FakeOrders() : super(ApiClient());
  final script = <Failure?>[]; // null = created
  final keys = <String>[];
  final bodies = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>> create(OrderRequest r,
      {required String idempotencyKey}) async {
    keys.add(idempotencyKey);
    bodies.add(r.toBody());
    final f = script.isEmpty ? null : script.removeAt(0);
    if (f != null) throw ApiException(f);
    return {'order_number': 'WEX-1'};
  }
}

class _FakeCart extends CartRepository {
  _FakeCart() : super(ApiClient());
  ApiException? validateResult;
  CartQuote? quoteResult;
  final validated = <String>[];
  final quotedWith = <String?>[];

  @override
  Future<CartQuote> validateCoupon(String code, QuoteArgs a) async {
    validated.add(code);
    if (validateResult != null) throw validateResult!;
    return quoteResult!;
  }

  @override
  Future<CartQuote> quote(QuoteArgs a) async {
    quotedWith.add(a.couponCode);
    return quoteResult ??
        const CartQuote(subtotal: 0, discount: 0, deliveryFee: 0, total: 0);
  }
}

ProductListItem _listItem() => const ProductListItem(
    id: 1,
    slug: 'a',
    type: 'laptop',
    name: 'HP',
    condition: 'new',
    priceSdg: 10,
    stockStatus: StockStatus.inStock);
