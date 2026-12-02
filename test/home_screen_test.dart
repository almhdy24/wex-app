import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/api_envelope.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/repositories/product_repository.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/home/home_screen.dart';
import 'package:wex_app/features/product/data/product_data.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';
import 'package:wex_app/ui/icons.dart';

import 'support/harness.dart';

class _Repo extends AppConfigRepository {
  final AppConfig cfg;
  _Repo(this.cfg);
  @override
  Future<AppConfig> cached() async => cfg;
  @override
  Future<AppConfig> load() async => cfg;
}

const _shop = Shop(
    name: 'wex',
    address: 'الخرطوم',
    phone: '',
    whatsapp: '249900000000',
    workingHours: '',
    shopMapLink: '',
    lockHours: 4,
    appDiscountPercent: 0,
    ordersEnabled: true,
    ordersDisabledMessage: '',
    tickerEnabled: false);

const _item = ProductListItem(
    id: 1,
    slug: 'hp',
    type: 'laptop',
    name: 'HP Probook 440 G7',
    condition: 'new',
    priceSdg: 1474400,
    stockStatus: StockStatus.inStock);

const _v1 = ProductListItem(
    id: 2,
    slug: 'dell',
    type: 'laptop',
    name: 'Dell Latitude 5420',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);
const _v2 = ProductListItem(
    id: 3,
    slug: 'lenovo',
    type: 'laptop',
    name: 'Lenovo ThinkPad T14',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

const _promo = Promotion(id: 1, placement: 'home_hero', title: 'عرض الأسبوع');

Future<void> _pump(WidgetTester t,
    {Map<String, int> counts = const {},
    List<TrustPoint> trust = const [],
    List<Promotion> promos = const [],
    bool viewed = false}) async {
  t.view.physicalSize = const Size(360, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(
    t,
    const HomeScreen(),
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuth()),
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      appConfigProvider.overrideWith(
          (ref) => AppConfigController(_Repo(AppConfig(trustPoints: trust)))),
      shopProvider.overrideWith((ref) async => _shop),
      featuredProvider.overrideWith((ref) async => const ProductPage(
          [_item], PageMeta(page: 1, perPage: 8, total: 1, totalPages: 1))),
      dealsProvider.overrideWith((ref) async => const <ProductListItem>[]),
      categoryCountsProvider.overrideWith((ref) async => counts),
      promotionsProvider('home_hero').overrideWith((ref) async => promos),
      promotionsProvider('home_strip')
          .overrideWith((ref) async => const <Promotion>[]),
      recentlyViewedProvider.overrideWith((ref) {
        final c = RecentlyViewedController(
            RecentlyViewedStore(MemoryKeyValueStore()));
        if (viewed) c.state = [_item, _v1, _v2];
        return c;
      }),
    ],
  );
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('empty store: no hero, no categories, no trust, no recent',
      (t) async {
    await _pump(t, counts: {'laptop': 5, 'phone': 0, 'accessory': 0});
    expect(t.takeException(), isNull);
    expect(find.text('عرض الأسبوع'), findsNothing);
    expect(find.text('الأقسام'), findsNothing); // only one category qualifies
    expect(find.text('ما شاهدته مؤخرًا'), findsNothing);
    expect(find.text('وصل حديثًا'), findsOneWidget);
    expect(find.text('لم تجد جهازك؟ اطلبه عبر واتساب.'), findsOneWidget);
    expect(find.text('لم تجد الجهاز الذي تريده؟'), findsNothing);
  });

  testWidgets('full home: order and plural sublabels', (t) async {
    await _pump(t,
        counts: {'laptop': 1, 'phone': 2, 'accessory': 3},
        trust: const [
          TrustPoint('أجهزة مستوردة', '', ''),
          TrustPoint('تثبيت السعر', '', ''),
          TrustPoint('استلام أو توصيل', '', ''),
        ],
        promos: const [_promo],
        viewed: true);
    expect(t.takeException(), isNull);
    double y(String s) => t.getTopLeft(find.text(s).first).dy;
    final order = [
      y('ابحث عن لابتوب أو ماركة'),
      y('عرض الأسبوع'),
      y('الأقسام'),
      y('أجهزة مستوردة'),
      y('وصل حديثًا'),
      y('ما شاهدته مؤخرًا'),
      y('لم تجد جهازك؟ اطلبه عبر واتساب.'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(order[i], greaterThan(order[i - 1]), reason: 'section $i');
    }
    expect(find.text('جهاز واحد'), findsOneWidget);
    expect(find.text('جهازان'), findsOneWidget);
    expect(find.text('3 قطع'), findsOneWidget);
    expect(find.text('لابتوب'), findsOneWidget);
  });

  testWidgets('without trust points the strip is absent', (t) async {
    await _pump(t, counts: {'laptop': 1, 'phone': 1});
    expect(find.text('أجهزة مستوردة'), findsNothing);
    expect(find.text('الأقسام'), findsOneWidget);
  });

  testWidgets('WhatsApp appears once on the home screen: the store card',
      (t) async {
    await _pump(t, counts: {
      'laptop': 1,
      'phone': 1
    }, promos: const [
      _promo,
      Promotion(
          id: 2,
          placement: 'home_hero',
          title: 'لم تجد ما تبحث عنه؟',
          actionType: PromoAction.whatsapp)
    ]);
    expect(find.byIcon(LucideIcons.messageCircle), findsOneWidget);
    expect(find.text('واتساب'), findsOneWidget);
    expect(find.text('لم تجد ما تبحث عنه؟'), findsNothing);
    expect(find.text('لم تجد الجهاز الذي تريده؟'), findsNothing);
  });
}
