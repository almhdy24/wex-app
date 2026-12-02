import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/home/product_rail.dart';
import 'package:wex_app/ui/product_card.dart';
import 'package:wex_app/ui/product_image.dart';

import '../support/harness.dart';

ProductListItem _item(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP Probook $id',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

Future<void> _pump(WidgetTester t, int n) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(
      t,
      Scaffold(
          body: SingleChildScrollView(
              child: HomeProductRail(
                  items: [for (var i = 1; i <= n; i++) _item(i)],
                  gridWhenFew: true))),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      ]);
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  for (final n in [1, 2]) {
    testWidgets(
        '$n new arrival(s): 2-column grid, every heart a full circle 8 dp inside its photo',
        (t) async {
      await _pump(t, n);
      expect(find.byKey(const ValueKey('product-grid')), findsOneWidget);
      expect(find.byKey(const ValueKey('product-rail')), findsNothing);
      final cards = find.byType(ProductCard);
      expect(cards, findsNWidgets(n));
      const half = (360 - 32 - 12) / 2;
      for (var i = 0; i < n; i++) {
        expect(t.getSize(cards.at(i)).width, closeTo(half, 1));
        final photo = t.getRect(find
            .descendant(of: cards.at(i), matching: find.byType(ProductPhoto))
            .first);
        final circle = t.getRect(find.descendant(
            of: cards.at(i),
            matching: find.byKey(const ValueKey('wishlist-heart-circle'))));
        expect(circle.width, circle.height);
        expect(circle.width, greaterThanOrEqualTo(32));
        expect(photo.right - circle.right, closeTo(8, 0.6));
        expect(circle.top - photo.top, closeTo(8, 0.6));
        expect(photo.contains(circle.topLeft), isTrue);
        expect(photo.contains(circle.bottomRight), isTrue);
        // not clipped by the card either
        final card = t.getRect(cards.at(i));
        expect(card.contains(circle.topLeft), isTrue);
        expect(card.contains(circle.bottomRight), isTrue);
      }
    });
  }

  testWidgets('three arrivals stay a rail', (t) async {
    await _pump(t, 3);
    expect(find.byKey(const ValueKey('product-rail')), findsOneWidget);
  });
}
