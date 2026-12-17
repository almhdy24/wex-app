import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/format/money.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/cart_item.dart';
import 'package:wex_app/data/models/cart_quote.dart';
import 'package:wex_app/data/models/catalog_meta.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/data/repositories/order_repository.dart';
import 'package:wex_app/features/checkout/domain/checkout_rules.dart';
import 'package:wex_app/features/checkout/domain/whatsapp_order.dart';
import 'package:wex_app/features/checkout/presentation/checkout_controller.dart';
import 'package:wex_app/features/checkout/presentation/checkout_screen.dart';

import 'support/harness.dart';

const _items = [
  CartItem(
      productId: 1,
      slug: 'a',
      name: 'HP 440 G7',
      priceSdg: 1474400,
      quantity: 2),
  CartItem(
      productId: 2,
      slug: 'b',
      name: 'Dell 5420',
      priceSdg: 900000,
      quantity: 1),
];

void main() {
  group('when the fallback applies', () {
    test(
        'only for transport failures and 502/503/504 (the server never answered)',
        () {
      expect(isUnreachable(const NetworkFailure()), isTrue);
      expect(isUnreachable(const TimeoutFailure()), isTrue);
      for (final s in [502, 503, 504]) {
        expect(isUnreachable(ServerFailure('', statusCode: s)), isTrue);
      }
      expect(isUnreachable(const ServerFailure('', statusCode: 500)), isFalse);
      expect(isUnreachable(const ValidationFailure('x', statusCode: 422)),
          isFalse);
      expect(isUnreachable(const UnauthorizedFailure('x', statusCode: 401)),
          isFalse);
      expect(
          isUnreachable(
              const IdempotencyKeyReusedFailure('x', statusCode: 409)),
          isFalse);
    });
  });

  group('message', () {
    const total = 1474400 * 2 + 900000;
    test('store, each item with quantity and SDG price, total, confirm line',
        () {
      final m =
          whatsAppOrderMessage(storeName: 'ويكس', items: _items, total: total);
      expect(m, contains('ويكس'));
      expect(m, contains('HP 440 G7'));
      expect(m, contains('× 2'));
      expect(m, contains(formatMoney(2948800)),
          reason: 'line total, formatted');
      expect(m, contains('Dell 5420'));
      expect(m, contains(formatMoney(3848800)));
      expect(m, contains('أرجو تأكيد الطلب.'));
      expect(m.split('\n').length, 5);
    });

    test('no phone unless typed; never an email', () {
      final without =
          whatsAppOrderMessage(storeName: 'ويكس', items: _items, total: total);
      expect(without, isNot(contains('رقم التواصل')));
      expect(without, isNot(contains('@')));
      final withPhone = whatsAppOrderMessage(
          storeName: 'ويكس', items: _items, total: total, phone: '0912345678');
      expect(withPhone, contains('رقم التواصل: 0912345678'));
      expect(withPhone, isNot(contains('@')));
      expect(
          whatsAppOrderMessage(
              storeName: 'ويكس', items: _items, total: total, phone: '  '),
          isNot(contains('رقم التواصل')));
    });
  });

  group('checkout screen', () {
    Future<List<({String number, String? text})>> pump(WidgetTester t,
        {required Failure fail,
        CartQuote? quote,
        String whatsapp = '0912345678'}) async {
      final opened = <({String number, String? text})>[];
      await pumpScreen(t, const CheckoutScreen(), overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth(const AuthState(
            bootstrapped: true,
            user: User(
                id: 1,
                name: 'م',
                email: 'secret@example.com',
                role: 'customer')))),
        shopProvider.overrideWith((ref) async => Shop(
            name: 'ويكس',
            address: '',
            phone: '',
            whatsapp: whatsapp,
            workingHours: '',
            shopMapLink: '',
            lockHours: 4,
            appDiscountPercent: 0,
            ordersEnabled: true,
            ordersDisabledMessage: '',
            tickerEnabled: false)),
        zonesProvider.overrideWith((ref) async => const <ShippingZone>[]),
        cartQuoteProvider.overrideWith((ref, args) async => quote),
        orderRepositoryProvider.overrideWithValue(_Orders(fail)),
        whatsAppOpenerProvider.overrideWithValue((n, {text}) async {
          opened.add((number: n, text: text));
        }),
      ], prefs: {
        'wex_cart_items': jsonEncode([for (final i in _items) i.toJson()]),
      });
      await t.pump(const Duration(milliseconds: 100));
      return opened;
    }

    testWidgets(
        'unavailable quantity offers cart correction instead of confirmation',
        (t) async {
      await pump(t,
          fail: const NetworkFailure(),
          quote: const CartQuote(
              subtotal: 100,
              discount: 0,
              deliveryFee: 0,
              total: 100,
              unavailableProductIds: {1}));
      expect(find.text(Ar.quantityUnavailable), findsOneWidget);
      expect(find.text(Ar.reviewCart), findsOneWidget);
      expect(find.text(Ar.confirmOrder), findsNothing);
      expect(find.text(Ar.estimatedTotal), findsNothing);
    });

    testWidgets('fallback amount is labelled as an estimate', (t) async {
      await pump(t, fail: const NetworkFailure());
      expect(find.text(Ar.estimatedTotal), findsOneWidget);
    });

    Future<void> place(WidgetTester t) async {
      final field = find.byType(TextField).first;
      await t.enterText(field, '0912345678');
      await t.pump();
      await t.tap(find.text(Ar.confirmOrder));
      await t.pump(const Duration(milliseconds: 200));
    }

    for (final f in <Failure>[
      const NetworkFailure(),
      const TimeoutFailure(),
      const ServerFailure('', statusCode: 503),
    ]) {
      testWidgets('${f.runtimeType} ${f.statusCode ?? ''}: the button appears',
          (t) async {
        await pump(t, fail: f);
        expect(find.byKey(const Key('whatsapp-fallback')), findsNothing,
            reason: 'not before a failure');
        await place(t);
        expect(find.byKey(const Key('whatsapp-fallback')), findsOneWidget);
        expect(find.text('اطلب عبر واتساب'), findsOneWidget);
        expect(find.textContaining('طلبك قيد التحقق'), findsOneWidget,
            reason: 'unknown outcome: the order is being verified');
        await t.pumpAndSettle(const Duration(seconds: 6));
      });
    }

    testWidgets('a 422 refusal does not show it', (t) async {
      await pump(t,
          fail: const ValidationFailure('x', statusCode: 422, fields: {
            'contact_phone': ['رقم غير صالح']
          }));
      await place(t);
      expect(find.byKey(const Key('whatsapp-fallback')), findsNothing);
      expect(find.textContaining('طلبك قيد التحقق'), findsNothing,
          reason: 'a refusal is not an unknown outcome');
    });

    testWidgets('hidden when the shop has no WhatsApp number', (t) async {
      await pump(t, fail: const NetworkFailure(), whatsapp: '');
      await place(t);
      expect(find.byKey(const Key('whatsapp-fallback')), findsNothing);
      await t.pumpAndSettle(const Duration(seconds: 6));
    });

    testWidgets('tapping it opens WhatsApp with the shop number and the order',
        (t) async {
      final opened = await pump(t, fail: const NetworkFailure());
      await place(t);
      await t.tap(find.byKey(const Key('whatsapp-fallback')));
      await t.pump();
      expect(opened, hasLength(1));
      expect(opened.single.number, '0912345678');
      final text = opened.single.text!;
      expect(text, contains('ويكس'));
      expect(text, contains('HP 440 G7'));
      expect(text, contains('× 2'));
      expect(text, contains('رقم التواصل: 0912345678'),
          reason: 'the phone was typed in the form');
      expect(text, isNot(contains('secret@example.com')));
      await t.pumpAndSettle(const Duration(seconds: 6));
    });
  });
}

class _Orders extends OrderRepository {
  final Failure fail;
  _Orders(this.fail) : super(ApiClient());
  @override
  Future<Map<String, dynamic>> create(OrderRequest r,
      {required String idempotencyKey}) async {
    throw ApiException(fail);
  }
}
