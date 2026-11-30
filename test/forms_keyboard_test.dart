import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_envelope.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/catalog_meta.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/data/repositories/product_repository.dart';
import 'package:wex_app/features/auth/login_screen.dart';
import 'package:wex_app/features/auth/verify_screen.dart';
import 'package:wex_app/features/catalog/domain/catalog_query.dart';
import 'package:wex_app/features/catalog/domain/facets.dart';
import 'package:wex_app/features/catalog/domain/product_listing_repository.dart';
import 'package:wex_app/features/catalog/presentation/catalog_controller.dart';
import 'package:wex_app/features/catalog/presentation/catalog_screen.dart';
import 'package:wex_app/features/checkout/presentation/checkout_screen.dart';
import 'package:wex_app/ui/buttons.dart';

import 'support/harness.dart';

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

class _EmptyProducts extends ProductRepository {
  _EmptyProducts() : super(ApiClient());
  @override
  Future<ProductPage> list(ProductQuery q) async =>
      ProductPage(const [], PageMeta.fromJson(null));
}

class _EmptyListing implements ProductListingRepository {
  @override
  Future<CursorPage> list(CatalogQuery query,
          {String? cursor, int limit = 20, bool refresh = false}) async =>
      const CursorPage([], null, false, 0);
  @override
  Future<Facets> facets(CatalogQuery query) async => Facets.empty;
}

final _cartPrefs = <String, Object>{
  'wex_cart_items': jsonEncode([
    {
      'product_id': 1,
      'slug': 'a',
      'name': 'HP BROPOOK 440 G7',
      'price_sdg': 1474400,
      'quantity': 1,
      'max_qty': 10,
      'condition': 'used_imported'
    },
  ]),
};

List<Override> _common({bool signedIn = true}) => [
      authControllerProvider.overrideWith((ref) => FakeAuth(AuthState(
          bootstrapped: true,
          user: signedIn
              ? const User(
                  id: 1, name: 'م', email: 'm@example.com', role: 'customer')
              : null))),
      shopProvider.overrideWith((ref) async => _shop),
      zonesProvider.overrideWith((ref) async => const [
            ShippingZone(id: 1, name: 'أم درمان', feeSdg: 5000),
          ]),
      brandsProvider.overrideWith((ref) async => const <Brand>[]),
      cartQuoteProvider.overrideWith((ref, args) async => null),
      promotionsProvider.overrideWith((ref, placement) async => const []),
      productRepositoryProvider.overrideWithValue(_EmptyProducts()),
      productListingRepositoryProvider.overrideWithValue(_EmptyListing()),
    ];

/// The primary action must be tappable without scrolling when it is a sticky bar, and
/// reachable by scrolling otherwise; either way nothing may overflow.
Future<void> _expectPrimaryHittable(WidgetTester t, Finder f,
    {bool mayScroll = false}) async {
  expect(f, findsOneWidget);
  if (mayScroll) {
    await t.ensureVisible(f);
    await t.pump();
  }
  expect(f.hitTestable(), findsOneWidget,
      reason: 'primary button must be hittable above the keyboard');
}

void main() {
  group('forms stay usable at 320x568, keyboard 300, text scale 1.3', () {
    testWidgets('login: Google button reachable, email mode CTA above keyboard',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      await pumpScreen(t, const LoginScreen(), overrides: _common());
      expect(t.takeException(), isNull);
      await _expectPrimaryHittable(t, find.text('المتابعة بحساب Google'),
          mayScroll: true);

      await t.ensureVisible(find.text('أو ادخل بالبريد الإلكتروني'));
      await t.tap(find.text('أو ادخل بالبريد الإلكتروني'));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      // The send-code CTA is a sticky bottom bar: hittable with NO scrolling.
      await _expectPrimaryHittable(
          t, find.widgetWithText(PrimaryButton, 'أرسل الرمز'));
      // The focused email field scrolls into view (visible + hittable).
      await t.ensureVisible(find.byType(TextField));
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('login with a longer error line still has no overflow',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      await pumpScreen(t, const LoginScreen(), overrides: _common());
      await t.ensureVisible(find.text('أو ادخل بالبريد الإلكتروني'));
      await t.tap(find.text('أو ادخل بالبريد الإلكتروني'));
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(find.byType(TextField), 'not-an-email');
      await t.tap(find.widgetWithText(PrimaryButton, 'أرسل الرمز'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('أدخل بريدًا إلكترونيًا صحيحًا'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets(
        'verify: confirm button above keyboard, error and name field fit',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      final auth = FakeAuth();
      await pumpScreen(t, const VerifyScreen(email: 'someone@example.com'),
          overrides: [
            authControllerProvider.overrideWith((ref) => auth),
          ]);
      expect(t.takeException(), isNull);
      await _expectPrimaryHittable(
          t, find.widgetWithText(PrimaryButton, 'تأكيد الدخول'));
      await t.enterText(find.byType(TextField).first, '12345');
      await t.tap(find.widgetWithText(PrimaryButton, 'تأكيد الدخول'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('الرمز مكوّن من 6 أرقام'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox()); // dispose timers
    });

    testWidgets('checkout (pickup): confirm bar above keyboard', (t) async {
      useSmallPhoneWithKeyboard(t);
      await pumpScreen(t, const CheckoutScreen(),
          overrides: _common(), prefs: _cartPrefs);
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      await _expectPrimaryHittable(
          t, find.widgetWithText(PrimaryButton, 'تأكيد الطلب'));
    });

    testWidgets('checkout (delivery): fields scroll, errors fit, CTA hittable',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      await pumpScreen(t, const CheckoutScreen(),
          overrides: _common(), prefs: _cartPrefs);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.text(Ar.delivery));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      // Submit empty: inline errors under the fields, no overflow.
      await t.tap(find.widgetWithText(PrimaryButton, 'تأكيد الطلب والتوصيل'));
      await t.pump(const Duration(milliseconds: 300));
      // The first invalid field (the address, or the zone above it) is focused and scrolled in.
      expect(find.text(Ar.addressNeeded), findsOneWidget);
      expect(t.takeException(), isNull);
      await _expectPrimaryHittable(
          t, find.widgetWithText(PrimaryButton, 'تأكيد الطلب والتوصيل'));
    });

    testWidgets(
        'catalog: search focused with the keyboard up keeps results visible',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      await pumpScreen(t, const CatalogScreen(),
          overrides: _common(), prefs: const {});
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      await t.tap(find.byType(TextField));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
    });
  });
}
