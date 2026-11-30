import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/compare/domain/compare_repository.dart';
import 'package:wex_app/features/compare/domain/compare_table.dart';
import 'package:wex_app/features/compare/presentation/compare_controller.dart';
import 'package:wex_app/features/compare/presentation/compare_screen.dart';
import 'package:wex_app/features/wishlist/presentation/wishlist_controller.dart';

import '../support/harness.dart';

ProductListItem item(int id, {int price = 1000}) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP Probook $id',
    condition: 'new',
    priceSdg: price,
    stockStatus: StockStatus.inStock);

Map<String, Object?> payload() => {
      'products': [
        {...item(1, price: 900).toJson(), 'brand': 'HP'},
        {...item(2, price: 1200).toJson(), 'brand': 'Dell'},
      ],
      'rows': [
        {
          'key': 'ram',
          'label': 'الرام',
          'group': 'memory',
          'unit': 'GB',
          'values': ['8', '16'],
          'different': true
        },
        {
          'key': 'os',
          'label': 'النظام',
          'group': 'basic',
          'values': ['Windows 11', 'Windows  11'],
          'different': true // server says so, the client recomputes
        },
        {
          'key': 'cam',
          'label': 'الكاميرا',
          'group': 'extra',
          'values': ['HD', null],
        },
      ],
    };

class _Repo implements CompareRepository {
  @override
  Future<CompareTable> fetch(List<int> ids) async =>
      parseCompareTable(payload());
}

void main() {
  group('compare diff', () {
    test('equal text ignoring spacing is not a difference', () {
      expect(rowDiffers(['Windows 11', ' Windows  11 ']), isFalse);
    });
    test('a missing value against a real one is a difference', () {
      expect(rowDiffers(['HD', null]), isTrue);
      expect(rowDiffers([null, '']), isFalse);
    });
    test('fewer than two products never differ', () {
      expect(rowDiffers(['a']), isFalse);
    });
    test('parse recomputes flags, aligns values and finds the cheapest', () {
      final t = parseCompareTable(payload());
      expect(t.products.map((p) => p.brand), ['HP', 'Dell']);
      expect(t.rows.map((r) => r.different), [true, false, true]);
      expect(t.differingRows.map((r) => r.key), ['ram', 'cam']);
      expect(t.cheapestIndex, 0);
      expect(cellText(null), compareMissing);
    });
    test('equal prices have no cheapest', () {
      final t = CompareTable(
          [CompareProduct(item(1), null), CompareProduct(item(2), null)],
          const []);
      expect(t.cheapestIndex, isNull);
    });
    test('short values list pads with null', () {
      final t = parseCompareTable({
        'products': [item(1).toJson(), item(2).toJson()],
        'rows': [
          {
            'key': 'a',
            'label': 'أ',
            'values': ['x']
          }
        ]
      });
      expect(t.rows.single.values, ['x', null]);
      expect(t.rows.single.different, isTrue);
    });
  });

  group('CompareController', () {
    test('holds three at most and persists', () async {
      final kv = MemoryKeyValueStore();
      final c = CompareController(kv);
      expect(c.toggle(item(1)), CompareToggle.added);
      expect(c.toggle(item(2)), CompareToggle.added);
      expect(c.toggle(item(3)), CompareToggle.added);
      expect(c.toggle(item(4)), CompareToggle.full);
      expect(c.state.map((e) => e.id), [1, 2, 3]);
      expect(c.toggle(item(2)), CompareToggle.removed);
      await Future<void>.delayed(Duration.zero);
      final again = CompareController(kv);
      await Future<void>.delayed(Duration.zero);
      expect(again.state.map((e) => e.id), [1, 3]);
    });
  });

  testWidgets('compare screen highlights differences and can filter to them',
      (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final kv = MemoryKeyValueStore();
    await pumpScreen(t, const CompareScreen(), overrides: [
      keyValueStoreProvider.overrideWithValue(kv),
      compareRepositoryProvider.overrideWithValue(_Repo()),
      compareControllerProvider.overrideWith((ref) => CompareController(kv)
        ..toggle(item(1))
        ..toggle(item(2))),
    ]);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('الرام'), findsOneWidget);
    expect(find.text('النظام'), findsOneWidget);
    expect(find.text('مختلف'), findsNWidgets(2));
    expect(find.text('الأقل سعرًا'), findsOneWidget);

    await t.tap(find.byType(Switch));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('النظام'), findsNothing);
    expect(find.text('الرام'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
