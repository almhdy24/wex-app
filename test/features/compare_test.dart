import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/cart/cart_controller.dart';
import 'package:wex_app/features/compare/domain/compare_repository.dart';
import 'package:wex_app/features/compare/domain/compare_table.dart';
import 'package:wex_app/features/compare/presentation/compare_controller.dart';
import 'package:wex_app/features/compare/presentation/compare_screen.dart';

import 'package:wex_app/l10n/tr.dart';
import 'package:wex_app/ui/skeleton.dart';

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

Map<String, Object?> payloadFor(List<int> ids) => {
      'products': [
        for (final id in ids)
          {...item(id, price: 900 + id * 100).toJson(), 'brand': 'HP'}
      ],
      'rows': [
        {
          'key': 'cpu',
          'label': 'المعالج',
          'group': 'basic',
          'values': [for (final _ in ids) 'Core i5'],
        },
        {
          'key': 'ram',
          'label': 'الرام',
          'group': 'memory',
          'unit': 'GB',
          // the server display already carries the unit ("8 GB")
          'values': [for (final id in ids) '${4 * id} GB'],
        },
        {
          'key': 'cam',
          'label': 'الكاميرا',
          'group': 'extra',
          'values': [for (final id in ids) id == 1 ? null : 'HD'],
        },
      ],
    };

/// Mirrors the API: deleted/inactive ids are left out of the answer (200, fewer products).
class FakeCompareRepository implements CompareRepository {
  final Set<int> gone;
  final Completer<void>? gate;
  Object? error;
  int fetches = 0;
  FakeCompareRepository({this.gone = const {}, this.gate, this.error});

  @override
  Future<CompareTable> fetch(List<int> ids) async {
    fetches++;
    await gate?.future;
    if (error != null) throw error!;
    return parseCompareTable(payloadFor([
      for (final id in ids)
        if (!gone.contains(id)) id
    ]));
  }
}

late ProviderContainer container;

Future<void> pumpCompare(
    WidgetTester t, int picked, FakeCompareRepository repo) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final kv = MemoryKeyValueStore();
  await pumpScreen(t, const CompareScreen(), overrides: [
    keyValueStoreProvider.overrideWithValue(kv),
    compareRepositoryProvider.overrideWithValue(repo),
    compareControllerProvider.overrideWith((ref) {
      final c = CompareController(kv);
      for (var i = 1; i <= picked; i++) {
        c.toggle(item(i));
      }
      return c;
    }),
  ]);
  container = ProviderScope.containerOf(t.element(find.byType(CompareScreen)));
  await t.pump(const Duration(milliseconds: 100));
}

List<int> pickedIds() =>
    [for (final p in container.read(compareControllerProvider)) p.id];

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

  group('compare screen', () {
    testWidgets('no device: empty state with a way to the store', (t) async {
      await pumpCompare(t, 0, FakeCompareRepository());
      expect(find.text('لم تختر أجهزة للمقارنة'), findsOneWidget);
      expect(find.text('تصفّح المتجر'), findsOneWidget);
    });

    testWidgets('one device: asks for another one, no table', (t) async {
      final repo = FakeCompareRepository();
      await pumpCompare(t, 1, repo);
      expect(find.text('اختر جهازًا آخر للمقارنة'), findsOneWidget);
      expect(find.text('تصفّح المتجر'), findsOneWidget);
      expect(repo.fetches, 0);
    });

    testWidgets('two devices: aligned columns, fixed label column, dash',
        (t) async {
      await pumpCompare(t, 2, FakeCompareRepository());
      expect(t.takeException(), isNull);
      expect(find.text(item(1).title.full), findsOneWidget);
      expect(find.text(item(2).title.full), findsOneWidget);
      for (final label in ['المعالج', 'الرام', 'الكاميرا', 'حالة الجهاز']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // missing value
      expect(find.text('—'), findsOneWidget);
      // unit comes from the server display once, never doubled
      expect(find.text('4 GB'), findsOneWidget);
      expect(find.textContaining('GB GB'), findsNothing);
      // same row = same top for both columns
      final a = t.getTopLeft(find.text('4 GB')).dy;
      final b = t.getTopLeft(find.text('8 GB')).dy;
      expect(a, b);
      // one add-to-cart and one remove per column
      expect(find.text(tr('compare.addToCart')), findsNWidgets(2));
      expect(find.byTooltip(tr('compare.remove')), findsNWidgets(2));
      // price is SDG only
      expect(find.textContaining('ج.س'), findsWidgets);
      expect(find.textContaining('AED'), findsNothing);
      expect(find.textContaining('درهم'), findsNothing);
    });

    testWidgets('three devices scroll sideways, labels stay put', (t) async {
      await pumpCompare(t, 3, FakeCompareRepository());
      expect(t.takeException(), isNull);
      expect(find.text(tr('compare.addToCart')), findsNWidgets(3));
      final before = t.getRect(find.text('الرام'));
      final scroll = find.byKey(const ValueKey('compare-scroll'));
      expect(scroll, findsOneWidget);
      await t.drag(scroll, const Offset(120, 0));
      await t.pumpAndSettle();
      final after = t.getRect(find.text('الرام'));
      expect(after, before);
      expect(
          t
              .state<ScrollableState>(find.descendant(
                  of: scroll, matching: find.byType(Scrollable)))
              .position
              .pixels,
          isNot(0));
    });

    testWidgets('loading shows a skeleton', (t) async {
      final gate = Completer<void>();
      await pumpCompare(t, 2, FakeCompareRepository(gate: gate));
      expect(find.byType(SkeletonBox), findsWidgets);
      gate.complete();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonBox), findsNothing);
      expect(find.text('الرام'), findsOneWidget);
    });

    testWidgets('error shows retry, retry loads the table', (t) async {
      final repo =
          FakeCompareRepository(error: const ApiException(ServerFailure('x')));
      await pumpCompare(t, 2, repo);
      expect(find.text('أعد المحاولة'), findsOneWidget);
      repo.error = null;
      await t.tap(find.text('أعد المحاولة'));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('الرام'), findsOneWidget);
    });

    testWidgets('a deleted device is dropped silently', (t) async {
      await pumpCompare(t, 3, FakeCompareRepository(gone: {2}));
      await t.pump(const Duration(milliseconds: 100));
      expect(pickedIds(), [1, 3]);
      expect(find.text('أعد المحاولة'), findsNothing);
      expect(find.text(item(2).title.full), findsNothing);
      expect(find.text(item(1).title.full), findsOneWidget);
      expect(find.text(item(3).title.full), findsOneWidget);
      expect(find.text(tr('compare.addToCart')), findsNWidgets(2));
    });

    testWidgets('deleting one of two leaves the one-device hint', (t) async {
      await pumpCompare(t, 2, FakeCompareRepository(gone: {1}));
      await t.pump(const Duration(milliseconds: 100));
      expect(pickedIds(), [2]);
      expect(find.text('أعد المحاولة'), findsNothing);
      expect(find.text('اختر جهازًا آخر للمقارنة'), findsOneWidget);
    });

    testWidgets('different-only toggle hides equal rows', (t) async {
      await pumpCompare(t, 2, FakeCompareRepository());
      expect(find.text('إظهار الفروق فقط'), findsOneWidget);
      await t.tap(find.byType(Switch));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('المعالج'), findsNothing);
      expect(find.text('الرام'), findsOneWidget);
    });

    testWidgets('column X removes that device', (t) async {
      await pumpCompare(t, 3, FakeCompareRepository());
      await t.tap(find.byTooltip(tr('compare.remove')).first);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(pickedIds().length, 2);
      expect(find.text(tr('compare.addToCart')), findsNWidgets(2));
    });

    testWidgets('column add-to-cart puts the device in the cart', (t) async {
      await pumpCompare(t, 2, FakeCompareRepository());
      await t.tap(find.text(tr('compare.addToCart')).first);
      await t.pump(const Duration(milliseconds: 100));
      expect(
          container.read(cartControllerProvider).map((e) => e.productId), [1]);
      expect(find.text(tr('cart.added')), findsOneWidget);
    });
  });
}
