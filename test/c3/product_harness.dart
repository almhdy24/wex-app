import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_envelope.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/repositories/product_repository.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/product/domain/product_alert.dart';
import 'package:wex_app/features/product/domain/product_meta.dart';
import 'package:wex_app/features/product/presentation/product_detail_screen.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';

import '../support/harness.dart';

class _Repo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => AppConfig.defaults;
  @override
  Future<AppConfig> load() async => AppConfig.defaults;
}

Shop testShop({String whatsapp = '249912345678', String address = ''}) => Shop(
    name: 'wex',
    address: address,
    phone: '',
    whatsapp: whatsapp,
    workingHours: '',
    shopMapLink: '',
    lockHours: 4,
    appDiscountPercent: 0,
    ordersEnabled: true,
    ordersDisabledMessage: '',
    tickerEnabled: false);

ProductImage testImage(int i) => ProductImage(id: i, path: '/img/$i.jpg');

ProductDetail testProduct(
        {String type = 'laptop',
        int price = 1474400,
        int images = 0,
        int? categoryId = 7,
        String slug = 'hp'}) =>
    ProductDetail(
      id: 1,
      slug: slug,
      type: type,
      name: 'HP Probook 440 G7',
      condition: 'used_imported',
      conditionGrade: 'A',
      priceSdg: price,
      stockStatus: StockStatus.inStock,
      categoryId: categoryId,
      categoryName: 'لابتوبات',
      images: [for (var i = 0; i < images; i++) testImage(i)],
      specs: const {'المعالج': 'Core i5', 'الرام': '16GB'},
    );

/// Pumps the product screen for [p] on a phone-sized view.
Future<void> pumpDetail(WidgetTester t, ProductDetail p,
    {Shop? shop,
    List<Override> extra = const [],
    double w = 360,
    double h = 6000,
    Brightness brightness = Brightness.light}) async {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(
    t,
    ProductDetailScreen(slug: p.slug),
    brightness: brightness,
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuth()),
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
      productDetailProvider(p.slug).overrideWith((ref) async => p),
      productMetaProvider(p.type)
          .overrideWith((ref) async => ProductMeta.empty),
      alertsProvider.overrideWith((ref) async => const <ProductAlert>[]),
      shopProvider.overrideWith((ref) async => shop ?? testShop()),
      ...extra,
    ],
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// Product repository stand-in: answers [list] with [items] (or throws), records every query.
class FakeProductRepo extends ProductRepository {
  final List<ProductListItem> items;
  final bool fail;
  final queries = <ProductQuery>[];
  FakeProductRepo(this.items, {this.fail = false}) : super(ApiClient());

  @override
  Future<ProductPage> list(ProductQuery q) async {
    queries.add(q);
    if (fail) throw Exception('offline');
    return ProductPage(
        items,
        PageMeta(
            page: 1, perPage: q.perPage, total: items.length, totalPages: 1));
  }
}
