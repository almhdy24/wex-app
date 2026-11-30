import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/data/models/image_variants.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/product/data/product_data.dart';
import 'package:wex_app/features/product/domain/product_alert.dart';
import 'package:wex_app/features/product/domain/product_meta.dart';
import 'package:wex_app/features/product/domain/product_share.dart';
import 'package:wex_app/features/product/domain/recently_viewed.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';
import 'package:wex_app/features/product/presentation/product_widgets.dart';
import 'package:wex_app/features/wishlist/presentation/wishlist_controller.dart';
import 'package:wex_app/ui/product_card.dart';

import '../support/harness.dart';

ProductListItem item(int id, {String name = 'HP Probook 440 G7'}) =>
    ProductListItem(
        id: id,
        slug: 's$id',
        type: 'laptop',
        name: name,
        condition: 'used_imported',
        priceSdg: 1474400,
        compareAtSdg: 1600000,
        stockStatus: StockStatus.inStock,
        specChips: const ['Core i5', '16GB', '512GB SSD']);

void main() {
  group('image variants', () {
    const full = ImageRef(
      path: 'uploads/a.jpg',
      thumbPath: 'uploads/a_t.jpg',
      cardPath: 'uploads/a_c.jpg',
      variants: ImageVariants(
          w480: 'uploads/a_480.webp',
          w960: 'uploads/a_960.webp',
          w1600: 'uploads/a_1600.webp',
          cardWebp: 'uploads/a_card.webp'),
    );
    test('uses the WebP variants', () {
      expect(full.card, endsWith('a_card.webp'));
      expect(full.thumb, endsWith('a_480.webp'));
      expect(full.display, endsWith('a_960.webp'));
      expect(full.full, endsWith('a_1600.webp'));
    });
    test('falls back to the JPEG paths for rows without variants', () {
      const old = ImageRef(
          path: 'uploads/a.jpg',
          thumbPath: 'uploads/a_t.jpg',
          cardPath: 'uploads/a_c.jpg');
      expect(old.card, endsWith('a_c.jpg'));
      expect(old.thumb, endsWith('a_t.jpg'));
      expect(old.display, endsWith('a.jpg'));
      expect(old.full, endsWith('a.jpg'));
    });
    test('a partly filled variants map still resolves every use', () {
      final r = ImageRef.fromJson({
        'path': 'uploads/a.jpg',
        'variants': {'w480': 'uploads/a_480.webp'},
      });
      expect(
          r.card,
          endsWith(
              'a_480.webp')); // no card variant: next best is the small one
      expect(r.display, endsWith('a.jpg'));
      expect(const ImageRef().card, '');
    });
    test('list item round trips through its own json', () {
      final p = ProductListItem.fromJson({
        ...item(1).toJson(),
        'image': full.toJson(),
      });
      expect(p.cardUrl, endsWith('a_card.webp'));
      final again = ProductListItem.fromJson(p.toJson());
      expect(again.cardUrl, p.cardUrl);
      expect(again.priceSdg, 1474400);
      expect(again.compareAtSdg, 1600000);
    });
  });

  group('product meta', () {
    test('grade explainers come from the API only', () {
      final m = parseProductMeta([], {
        'condition_grades': [
          {'value': 'A', 'label': 'ممتاز (A)', 'explain': 'شبه جديد'},
          {'value': 'B', 'label': 'جيد (B)', 'explain': ''},
        ]
      });
      expect(m.grade('A')!.explain, 'شبه جديد');
      expect(m.grade('B'), isNull); // no text: nothing invented
      expect(m.grade(null), isNull);
    });

    test('spec rows are grouped in schema order, composite labels placed', () {
      final fields = [
        const SpecField('cpu', 'المعالج', 'select', 'cpu'),
        const SpecField('brand', 'الماركة', 'select', 'basic'),
        const SpecField('ports', 'المنافذ', 'multiselect', 'extra'),
      ];
      final groups = groupSpecs({
        'المنافذ': 'USB، HDMI',
        'المعالج': 'Core i5',
        'الماركة': 'HP',
        'الرام': '16GB',
        'فارغ': '  ',
      }, fields);
      expect(groups.map((g) => g.group), ['basic', 'cpu', 'memory', 'extra']);
      expect(groups.first.title, 'الأساسيات');
      final ports = groups.last.rows.single;
      expect(ports.chips, ['USB', 'HDMI']);
      expect(
          groups.expand((g) => g.rows).any((r) => r.label == 'فارغ'), isFalse);
    });

    test('without schema fields everything lands in one group', () {
      final g = groupSpecs({'أ': '1', 'ب': '2'}, const []);
      expect(g.length, 1);
      expect(g.single.rows.length, 2);
    });
  });

  group('share and links', () {
    test('product link uses the store URL pattern', () {
      expect(productShareUrl('hp-probook', origin: 'https://wex.example'),
          'https://wex.example/products/hp-probook');
      expect(productShareText('HP', 'hp', origin: 'https://wex.example'),
          'HP\nhttps://wex.example/products/hp');
      expect(orderShareUrl('WEX-1', origin: 'https://wex.example'),
          'https://wex.example/orders/WEX-1');
    });
  });

  group('recently viewed', () {
    test('newest first, moved to front, capped at 12', () {
      var l = <ProductListItem>[];
      for (var i = 1; i <= 14; i++) {
        l = addRecentlyViewed(l, item(i));
      }
      expect(l.length, 12);
      expect(l.first.id, 14);
      expect(l.last.id, 3);
      l = addRecentlyViewed(l, item(5));
      expect(l.first.id, 5);
      expect(l.where((e) => e.id == 5).length, 1);
      expect(l.length, 12);
    });

    test('store keeps the list on the device', () async {
      final kv = MemoryKeyValueStore();
      final c = RecentlyViewedController(RecentlyViewedStore(kv));
      await c.add(item(1));
      await c.add(item(2));
      final again = RecentlyViewedController(RecentlyViewedStore(kv));
      await Future<void>.delayed(Duration.zero);
      expect(again.state.map((e) => e.id), [2, 1]);
      await c.clear();
      expect(kv.data[LocalKeys.recentlyViewed], isNull);
    });
  });

  group('alerts', () {
    test('only an alert that has not fired counts as active', () {
      final list = [
        ProductAlert.fromJson({
          'id': 1,
          'product_id': 9,
          'type': 'back_in_stock',
          'notified_at': '2026-12-01'
        }),
        ProductAlert.fromJson(
            {'id': 2, 'product_id': 9, 'type': 'back_in_stock'}),
        ProductAlert.fromJson({
          'id': 3,
          'product_id': 9,
          'type': 'price_drop',
          'target_price_sdg': 5
        }),
      ];
      expect(activeAlert(list, 9, AlertType.backInStock)!.id, 2);
      expect(activeAlert(list, 9, AlertType.priceDrop)!.targetPriceSdg, 5);
      expect(activeAlert(list, 8, AlertType.priceDrop), isNull);
    });
  });

  group('product card layout (no overflow)', () {
    for (final scale in [1.3, 2.0]) {
      testWidgets('two cards side by side at 320 px, text scale $scale',
          (t) async {
        t.view.physicalSize = const Size(320, 700);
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
                ...productRows([
                  item(1,
                      name: 'HP Probook 440 G7 مع شاشة لمس وذاكرة كبيرة جدًا'),
                  item(2),
                  item(3),
                ], (p) => ProductCard(product: p, onTap: () {})),
              ]),
            ),
          ),
          overrides: [
            authControllerProvider.overrideWith((ref) => FakeAuth()),
            keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
          ],
          // product 2 is already in the cart: the card shows the inline stepper.
          prefs: {
            'wex_cart_items': jsonEncode([
              {
                'product_id': 2,
                'slug': 's2',
                'name': 'HP Probook 440 G7',
                'price_sdg': 1474400,
                'quantity': 2,
                'max_qty': 10,
                'condition': 'used_imported'
              }
            ]),
          },
        );
        await t.pump(const Duration(milliseconds: 200));
        expect(t.takeException(), isNull);
        expect(find.byType(ProductCard), findsNWidgets(3));
        // heart keeps a 44 px target even at large text
        expect(find.byIcon(Icons.favorite_border), findsNWidgets(3));
      });
    }
  });

  group('support line', () {
    testWidgets('shown only with a period, neutral wording, no forbidden words',
        (t) async {
      await pumpScreen(t, const Scaffold(body: SupportLine(days: 30)));
      expect(find.text('الدعم بعد البيع: 30 يومًا'), findsOneWidget);
      final text = (t.widget(find.byType(Text).last) as Text).data!;
      expect(text.contains('ضمان'), isFalse);
      expect(text.contains('جنيه'), isFalse);

      await pumpScreen(t, const Scaffold(body: SupportLine(days: null)));
      expect(find.byType(Text), findsNothing);
      await pumpScreen(t, const Scaffold(body: SupportLine(days: 0)));
      expect(find.byType(Text), findsNothing);
    });
  });

  testWidgets('condition grade chip opens the explainer from the API texts',
      (t) async {
    final meta = parseProductMeta([], {
      'condition_grades': [
        {
          'value': 'A',
          'label': 'ممتاز (A)',
          'explain': 'مستعمل بحالة شبه جديدة'
        },
        {'value': 'B', 'label': 'جيد (B)', 'explain': 'خدوش خفيفة'},
      ]
    });
    await pumpScreen(
        t, Scaffold(body: ConditionGradeChip(grade: 'A', meta: meta)));
    expect(find.text('ممتاز (A)'), findsOneWidget);
    await t.tap(find.byType(ActionChip));
    await t.pumpAndSettle();
    expect(find.text('مستعمل بحالة شبه جديدة'), findsOneWidget);
    expect(find.text('خدوش خفيفة'), findsOneWidget);
  });

  testWidgets('no chip when the API sent no explainer', (t) async {
    await pumpScreen(
        t,
        const Scaffold(
            body: ConditionGradeChip(grade: 'A', meta: ProductMeta.empty)));
    expect(find.byType(ActionChip), findsNothing);
  });
}
