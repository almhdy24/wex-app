import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/cart_item.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/cart/cart_controller.dart';
import 'package:wex_app/features/home/product_rail.dart';
import 'package:wex_app/features/home/trust_strip.dart';
import 'package:wex_app/ui/app_scaffold.dart';
import 'package:wex_app/ui/bottom_nav.dart';
import 'package:wex_app/ui/cart_action.dart';
import 'package:wex_app/ui/notif_action.dart';
import 'package:wex_app/ui/product_card.dart';
import 'package:wex_app/ui/product_image.dart';
import 'package:wex_app/ui/promo_card.dart';

import 'support/harness.dart';

ProductListItem item(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP Probook $id',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

class _Cart extends CartController {
  _Cart(int qty) {
    state = [
      CartItem(
          productId: 1,
          slug: 's',
          name: 'n',
          priceSdg: 1,
          quantity: qty,
          maxQty: 500)
    ];
  }
}

class _ConfigRepo extends AppConfigRepository {
  final AppConfig config;
  _ConfigRepo(this.config);
  @override
  Future<AppConfig> cached() async => config;
  @override
  Future<AppConfig> load() async => config;
}

void phone(WidgetTester t, {double w = 360, double h = 800}) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

List<Override> base() => [
      authControllerProvider.overrideWith((ref) => FakeAuth()),
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
    ];

void main() {
  group('cart badge', () {
    Future<void> pumpBadge(WidgetTester t, int qty) async {
      phone(t);
      await pumpScreen(
          t,
          const Scaffold(
              body: Align(
                  alignment: AlignmentDirectional.topEnd, child: CartAction())),
          overrides: [
            ...base(),
            cartControllerProvider.overrideWith((ref) => _Cart(qty)),
          ]);
    }

    testWidgets('shows 99+ above 99', (t) async {
      await pumpBadge(t, 120);
      expect(find.text('99+'), findsOneWidget);
      expect(find.text('120'), findsNothing);
    });

    testWidgets('shows the number up to 99', (t) async {
      await pumpBadge(t, 99);
      expect(find.text('99'), findsOneWidget);
    });

    testWidgets('single digit is a full 18 dp circle, inset from the edge',
        (t) async {
      await pumpBadge(t, 3);
      final badge = find
          .ancestor(of: find.text('3'), matching: find.byType(Container))
          .first;
      final size = t.getSize(badge);
      expect(size.width, greaterThanOrEqualTo(18));
      expect(size.width, size.height);
      final screenW = t.view.physicalSize.width;
      expect(screenW - t.getRect(badge).right, greaterThanOrEqualTo(2));
      expect(t.getRect(badge).top, greaterThanOrEqualTo(2));
    });
  });

  group('bell', () {
    Future<void> pumpBell(WidgetTester t, int unread) async {
      phone(t);
      await pumpScreen(t, const Scaffold(body: Center(child: NotifAction())),
          overrides: [
            ...base(),
            unreadCountProvider.overrideWith((ref) async => unread),
          ]);
      await t.pump(const Duration(milliseconds: 100));
    }

    Finder dot() => find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
        w.constraints?.maxWidth == 8);

    testWidgets('unread shows the dot', (t) async {
      await pumpBell(t, 2);
      expect(dot(), findsOneWidget);
    });

    testWidgets('nothing unread shows no dot', (t) async {
      await pumpBell(t, 0);
      expect(dot(), findsNothing);
    });
  });

  group('wishlist heart on a card', () {
    testWidgets('full circle with an 8 dp inset inside the photo, not clipped',
        (t) async {
      phone(t, w: 360);
      await pumpScreen(
          t,
          Scaffold(
              body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                      width: 170,
                      child: ProductCard(product: item(1), onTap: () {})))),
          overrides: base());
      await t.pump(const Duration(milliseconds: 200));
      final photo = t.getRect(find.byType(ProductPhoto).first);
      final circle =
          t.getRect(find.byKey(const ValueKey('wishlist-heart-circle')));
      expect(circle.width, circle.height);
      expect(circle.width, greaterThanOrEqualTo(32));
      // RTL: the heart sits at the start (right) corner
      expect(photo.right - circle.right, closeTo(8, 0.6));
      expect(circle.top - photo.top, closeTo(8, 0.6));
      expect(photo.contains(circle.topLeft), isTrue);
      expect(photo.contains(circle.bottomRight), isTrue);
    });
  });

  group('latest products layout', () {
    Future<void> pumpRail(WidgetTester t, int n) async {
      phone(t);
      await pumpScreen(
          t,
          Scaffold(
              body: SingleChildScrollView(
                  child: HomeProductRail(
                      items: [for (var i = 1; i <= n; i++) item(i)],
                      gridWhenFew: true))),
          overrides: base());
      await t.pump(const Duration(milliseconds: 200));
    }

    testWidgets('one product: a 2-column grid, card is half the row',
        (t) async {
      await pumpRail(t, 1);
      expect(find.byKey(const ValueKey('product-grid')), findsOneWidget);
      expect(find.byType(ProductCard), findsOneWidget);
      final w = t.getSize(find.byType(ProductCard)).width;
      expect(w, closeTo((360 - 32 - 12) / 2, 1));
    });

    testWidgets('two products fill the row side by side', (t) async {
      await pumpRail(t, 2);
      expect(find.byKey(const ValueKey('product-grid')), findsOneWidget);
      final a = t.getRect(find.byType(ProductCard).at(0));
      final b = t.getRect(find.byType(ProductCard).at(1));
      expect((a.width - b.width).abs(), lessThan(1));
      expect(a.top, b.top);
      expect(a.width + b.width + 12 + 32, closeTo(360, 1));
    });

    testWidgets('three products stay a scrolling rail', (t) async {
      await pumpRail(t, 3);
      expect(find.byKey(const ValueKey('product-rail')), findsOneWidget);
      expect(find.byKey(const ValueKey('product-grid')), findsNothing);
    });
  });

  group('bottom padding', () {
    testWidgets('scroll views keep nav height + safe inset below the list',
        (t) async {
      phone(t, w: 360, h: 640);
      t.view.padding = const FakeViewPadding(bottom: 20);
      t.view.viewPadding = const FakeViewPadding(bottom: 20);
      addTearDown(t.view.resetPadding);
      late EdgeInsets pad;
      await pumpScreen(t, Builder(builder: (context) {
        pad = AppScaffold.listPadding(context);
        return Scaffold(
            body: ListView(padding: pad, children: [
          for (var i = 0; i < 30; i++)
            SizedBox(height: 60, child: Text('row $i', key: Key('r$i')))
        ]));
      }));
      expect(pad.bottom, kBottomNavHeight + 20);
      await t.drag(find.byType(ListView), const Offset(0, -5000));
      await t.pumpAndSettle();
      // the last row ends at least a nav height above the bottom of the viewport
      final last = t.getRect(find.byKey(const Key('r29')));
      expect(640 - last.bottom, greaterThanOrEqualTo(kBottomNavHeight + 20));
    });
  });

  group('banner', () {
    const long = Promotion(
        id: 1,
        placement: 'home_hero',
        title:
            'عنوان طويل جدا جدا جدا لعرض خاص بأجهزة الحاسوب المحمولة المستوردة',
        subtitle:
            'وصف طويل جدا جدا يمتد على عدة أسطر ليختبر أن النص لا يتجاوز سطرين أبدا ولا يلمس الزر',
        badgeText: 'جديد',
        ctaLabel: 'تسوق الآن');

    Future<void> pumpBanner(WidgetTester t, double scale) async {
      phone(t);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await pumpScreen(
          t,
          Scaffold(
              body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: PromoCard(promo: long, onTap: () {}))),
          overrides: base());
    }

    for (final scale in [1.0, 1.4]) {
      testWidgets(
          'long copy at scale $scale: 2 lines max, button 16 dp above the edge',
          (t) async {
        await pumpBanner(t, scale);
        expect(t.takeException(), isNull);
        final title = t.widget<Text>(find.text(long.title));
        final sub = t.widget<Text>(find.text(long.subtitle!));
        expect(title.maxLines, 2);
        // the subtitle drops to one line when two would push the card past 200 dp (1x text)
        expect(sub.maxLines, scale == 1.0 ? 1 : 2);
        if (scale == 1.0) {
          expect(t.getSize(find.byType(PromoCard)).height,
              lessThanOrEqualTo(200.01));
        }
        final card = t.getRect(find.byType(PromoCard));
        final button = t.getRect(find.text('تسوق الآن'));
        // the button's own box is 40 high around the label
        expect(card.bottom - button.bottom - (40 - button.height) / 2,
            greaterThanOrEqualTo(16));
      });
    }
  });

  group('trust strip', () {
    const points = [
      TrustPoint('عاين الجهاز عند الاستلام', '', 'shield-check', 'returns'),
      TrustPoint(
          'ادفع بالتحويل البنكي', 'يُؤكَّد بعد التحقق', 'landmark', 'terms'),
      TrustPoint('استلام من المحل أو توصيل', '', 'truck', 'delivery'),
    ];

    testWidgets('each point opens its policy page; targets are 44 dp',
        (t) async {
      phone(t);
      final opened = <String>[];
      const cfg = AppConfig(trustPoints: points, policyUrls: {
        'returns': '/returns',
        'terms': '/terms',
        'delivery': 'https://example.com/delivery'
      });
      await pumpScreen(t, Scaffold(body: TrustStrip(onOpen: opened.add)),
          overrides: [
            ...base(),
            appConfigProvider
                .overrideWith((ref) => AppConfigController(_ConfigRepo(cfg))),
          ]);
      await t.pump(const Duration(milliseconds: 100));
      for (final p in points) {
        expect(t.getSize(find.text(p.title)).height, greaterThan(0));
        final cell = find.ancestor(
            of: find.text(p.title), matching: find.byType(InkWell));
        expect(t.getSize(cell).height, greaterThanOrEqualTo(44));
        expect(t.getSize(cell).width, greaterThanOrEqualTo(44));
      }
      await t.tap(find.text(points[0].title));
      await t.tap(find.text(points[1].title));
      await t.tap(find.text(points[2].title));
      // every point opens the in-app reader; policy_urls only decides the slug
      expect(opened, ['/policy/returns', '/policy/terms', '/policy/delivery']);
    });

    test('app-config parsing keeps the target and the sub line', () {
      final c = AppConfig.fromJson({
        'trust_points': [
          {
            'icon': 'truck',
            'title': 't',
            'sub': 'line',
            'target': 'delivery',
            'active': true
          }
        ]
      });
      expect(c.trustPoints.single.target, 'delivery');
      expect(c.trustPoints.single.body, 'line');
    });
  });
}
