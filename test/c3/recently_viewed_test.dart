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
import 'package:wex_app/data/repositories/product_repository.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/home/home_screen.dart';
import 'package:wex_app/features/product/data/product_data.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';
import 'package:wex_app/features/product/presentation/product_widgets.dart';

import '../support/harness.dart';

ProductListItem _p(int id, String name) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: name,
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

final _a = _p(1, 'Dell Latitude 5420');
final _b = _p(2, 'Lenovo ThinkPad T14');
final _c = _p(3, 'Asus Vivobook 15');

class _Repo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => AppConfig.defaults;
  @override
  Future<AppConfig> load() async => AppConfig.defaults;
}

Future<void> _home(WidgetTester t,
    {required List<ProductListItem> arrivals,
    required List<ProductListItem> viewed}) async {
  t.view.physicalSize = const Size(360, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(t, const HomeScreen(), overrides: [
    authControllerProvider.overrideWith((ref) => FakeAuth()),
    keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
    appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
    featuredProvider.overrideWith((ref) async => ProductPage(arrivals,
        PageMeta(page: 1, perPage: 8, total: arrivals.length, totalPages: 1))),
    dealsProvider.overrideWith((ref) async => const <ProductListItem>[]),
    categoryCountsProvider.overrideWith((ref) async => const <String, int>{}),
    promotionsProvider('home_hero')
        .overrideWith((ref) async => const <Promotion>[]),
    promotionsProvider('home_strip')
        .overrideWith((ref) async => const <Promotion>[]),
    recentlyViewedProvider.overrideWith((ref) {
      final c =
          RecentlyViewedController(RecentlyViewedStore(MemoryKeyValueStore()));
      c.state = viewed;
      return c;
    }),
  ]);
  await t.pump(const Duration(milliseconds: 300));
}

Finder _inRail(String s) => find.descendant(
    of: find.byType(ProductRail), matching: find.text(normalizeName(s)));

String normalizeName(String s) =>
    _all.firstWhere((p) => p.name == s).title.full;
final _all = [_a, _b, _c];

void main() {
  group('recentlyViewedToShow', () {
    test('drops excluded ids and keeps the order', () {
      expect(recentlyViewedToShow([_a, _b, _c], excludeIds: {2}), [_a, _c]);
    });
    test('hides everything when fewer than minItems remain', () {
      expect(recentlyViewedToShow([_a, _b], excludeIds: {1}, minItems: 2),
          isEmpty);
      expect(recentlyViewedToShow([_a, _b, _c], excludeIds: {1}, minItems: 2),
          [_b, _c]);
    });
    test('default keeps a single item', () {
      expect(recentlyViewedToShow([_a]), [_a]);
    });
  });

  testWidgets('home: products shown under new arrivals are not repeated',
      (t) async {
    await _home(t, arrivals: [_a], viewed: [_a, _b, _c]);
    expect(find.text('ما شاهدته مؤخرًا'), findsOneWidget);
    expect(_inRail(_b.name), findsOneWidget);
    expect(_inRail(_c.name), findsOneWidget);
    expect(_inRail(_a.name), findsNothing);
  });

  testWidgets('home: a single leftover hides the whole section', (t) async {
    await _home(t, arrivals: [_a], viewed: [_a, _b]);
    expect(find.text('ما شاهدته مؤخرًا'), findsNothing);
    expect(find.text(_b.title.full), findsNothing);
  });

  testWidgets('home: everything already in new arrivals hides the section',
      (t) async {
    await _home(t, arrivals: [_a, _b], viewed: [_a, _b, _c]);
    expect(find.text('ما شاهدته مؤخرًا'), findsNothing);
  });

  testWidgets('product page rail never lists the current product', (t) async {
    await pumpScreen(
        t,
        const Scaffold(
            body:
                SingleChildScrollView(child: RecentlyViewedRail(excludeId: 2))),
        overrides: [
          authControllerProvider.overrideWith((ref) => FakeAuth()),
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
          recentlyViewedProvider.overrideWith((ref) {
            final c = RecentlyViewedController(
                RecentlyViewedStore(MemoryKeyValueStore()));
            c.state = [_a, _b, _c];
            return c;
          }),
        ]);
    await t.pump(const Duration(milliseconds: 100));
    expect(_inRail(_b.name), findsNothing);
    expect(_inRail(_a.name), findsOneWidget);
  });
}
