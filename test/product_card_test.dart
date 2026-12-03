import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/image_variants.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/l10n/tr.dart';
import 'package:wex_app/ui/icons.dart';
import 'package:wex_app/ui/money_text.dart';
import 'package:wex_app/ui/product_card.dart';
import 'package:wex_app/ui/product_image.dart';

import 'support/harness.dart';

ProductListItem _item(
        {int id = 1,
        int? qty,
        String condition = 'used_imported',
        String? grade,
        int price = 99999999,
        StockStatus stock = StockStatus.inStock}) =>
    ProductListItem(
        id: id,
        slug: 's$id',
        type: 'laptop',
        name: 'HP Probook 440 G7 مع شاشة لمس وذاكرة كبيرة',
        condition: condition,
        conditionGrade: grade,
        priceSdg: price,
        stockStatus: stock,
        stockQty: qty,
        specChips: const ['Core i5', '16GB', '512GB SSD']);

Future<void> _pump(WidgetTester t, ProductListItem p,
    {double scale = 1.0}) async {
  t.view.physicalSize = const Size(320, 800);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  await pumpScreen(
    t,
    Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          ...productRows(
              [p, _item(id: 2)], (x) => ProductCard(product: x, onTap: () {})),
        ]),
      ),
    ),
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuth()),
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
    ],
  );
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('card layout at 320dp, scale $scale', (t) async {
      final sem = t.ensureSemantics();
      await _pump(t, _item(qty: 1), scale: scale);
      expect(t.takeException(), isNull);
      final card = find.byType(ProductCard).first;
      final photo =
          find.descendant(of: card, matching: find.byType(ProductPhoto));
      final w = t.widget<ProductPhoto>(photo);
      expect(w.fit, BoxFit.cover);
      expect(w.aspectRatio, 4 / 3);
      final pr = t.getRect(photo);
      expect(pr.width / pr.height, closeTo(4 / 3, 0.01));

      // Add button: 40px circle at the bottom-end corner (left in RTL) of the IMAGE.
      final add = find.bySemanticsLabel(RegExp(r'^أضف .+ إلى السلة$'));
      expect(add, findsWidgets);
      final addBox = find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
              (x) => x is SizedBox && x.width == 40 && x.height == 40));
      final ar = t.getRect(addBox);
      expect(ar.size, const Size(40, 40));
      expect(ar.bottom, lessThanOrEqualTo(pr.bottom));
      expect(ar.bottom, greaterThan(pr.bottom - 16));
      expect(ar.left, greaterThanOrEqualTo(pr.left));
      expect(ar.left - pr.left, lessThan(16));

      // Heart: top-start (right in RTL).
      final heart = t.getRect(find.descendant(
          of: card, matching: find.byIcon(Icons.favorite_border)));
      expect(heart.top, lessThan(pr.top + 44));
      expect(pr.right - heart.right, lessThan(16));

      // Price on its own row, below the image, with the full currency visible.
      final money =
          find.descendant(of: card, matching: find.byType(MoneyText)).last;
      final mr = t.getRect(money);
      expect(mr.top, greaterThan(pr.bottom));
      expect(find.textContaining('ج.س', findRichText: true), findsWidgets);
      for (final x in t.widgetList<Text>(
          find.descendant(of: money, matching: find.byType(Text)))) {
        expect(x.overflow, isNot(TextOverflow.ellipsis));
      }

      // Title is at most two lines, summary one line.
      final title = t.widgetList<Text>(find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
              (x) => x is Text && (x.data ?? '').contains('شاشة'))));
      expect(title, isNotEmpty);
      expect(title.first.maxLines, 2);
      // The fixed "used imported" chip is gone from cards.
      expect(find.text('مستعمل مستورد'), findsNothing);
      sem.dispose();
    });
  }

  testWidgets('stock chip only when 1 or 2 are left', (t) async {
    await _pump(t, _item(qty: 1));
    expect(find.text(tr('stock.left.1')), findsOneWidget);
    await _pump(t, _item(qty: 2));
    expect(find.text(tr('stock.left.2')), findsOneWidget);
    await _pump(t, _item(qty: 3));
    expect(find.textContaining('بقي'), findsNothing);
    await _pump(t, _item());
    expect(find.textContaining('بقي'), findsNothing);
  });

  testWidgets('condition chip: grade label, new, nothing for used imported',
      (t) async {
    await _pump(t, _item(condition: 'new'));
    expect(find.text('جديد'), findsWidgets);
    await _pump(t, _item(grade: 'A'));
    expect(find.text('حالة ممتازة'), findsOneWidget);
    await _pump(t, _item(grade: 'B'));
    expect(find.text('حالة جيدة جدًا'), findsOneWidget);
    await _pump(t, _item(grade: 'C'));
    expect(find.text('حالة جيدة'), findsOneWidget);
  });

  testWidgets('out of stock: no add button', (t) async {
    await _pump(t, _item(stock: StockStatus.outOfStock));
    final card = find.byType(ProductCard).first;
    expect(find.descendant(of: card, matching: find.byIcon(LucideIcons.plus)),
        findsNothing);
    expect(find.text('نفد من المخزون'), findsOneWidget);
  });

  test('card image prefers the 640x480 card variant over the thumbnail', () {
    const p = ProductListItem(
        id: 1,
        slug: 's',
        type: 'laptop',
        name: 'x',
        condition: 'new',
        priceSdg: 1,
        stockStatus: StockStatus.inStock,
        thumbPath: 'u/a_t.jpg',
        imagePath: 'u/a.jpg',
        cardPath: 'u/a_c.jpg',
        variants: ImageVariants(cardWebp: 'u/a_c.webp', w480: 'u/a_480.webp'));
    expect(p.cardUrl, endsWith('u/a_c.webp'));
    const noCard = ProductListItem(
        id: 1,
        slug: 's',
        type: 'laptop',
        name: 'x',
        condition: 'new',
        priceSdg: 1,
        stockStatus: StockStatus.inStock,
        thumbPath: 'u/a_t.jpg',
        imagePath: 'u/a.jpg');
    expect(noCard.cardUrl, endsWith('u/a.jpg'));
  });
}
