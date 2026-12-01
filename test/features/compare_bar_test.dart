import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/compare/presentation/compare_controller.dart';
import 'package:wex_app/features/compare/presentation/compare_widgets.dart';
import 'package:wex_app/ui/buttons.dart';
import 'package:wex_app/ui/icons.dart';

import '../support/harness.dart';

ProductListItem item(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP Probook $id',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

Future<MemoryKeyValueStore> pumpBar(WidgetTester t, int n,
    {double width = 360, double textScale = 1}) async {
  t.view.physicalSize = Size(width, 800);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  final kv = MemoryKeyValueStore();
  await pumpScreen(
      t,
      const Scaffold(
          body: SizedBox.expand(key: Key('content')),
          bottomNavigationBar: CompareTray()),
      overrides: [
        keyValueStoreProvider.overrideWithValue(kv),
        compareControllerProvider.overrideWith((ref) {
          final c = CompareController(kv);
          for (var i = 1; i <= n; i++) {
            c.toggle(item(i));
          }
          return c;
        }),
      ]);
  await t.pump(const Duration(milliseconds: 100));
  return kv;
}

FilledButton cta(WidgetTester t) => t.widget<FilledButton>(find.descendant(
    of: find.byType(PrimaryButton), matching: find.byType(FilledButton)));

void main() {
  testWidgets('no item: no bar', (t) async {
    await pumpBar(t, 0);
    expect(find.byType(PrimaryButton), findsNothing);
    expect(find.byIcon(LucideIcons.x), findsNothing);
  });

  testWidgets('one item: thumbnail, pick-one hint, disabled button', (t) async {
    await pumpBar(t, 1);
    expect(t.takeException(), isNull);
    expect(find.text('اختر جهازًا آخر للمقارنة'), findsOneWidget);
    expect(find.text('قارن (1)'), findsOneWidget);
    expect(cta(t).onPressed, isNull);
    expect(find.byIcon(LucideIcons.x), findsOneWidget);
  });

  for (final n in [2, 3]) {
    testWidgets('$n items: thumbnails and an enabled primary button',
        (t) async {
      await pumpBar(t, n);
      expect(t.takeException(), isNull,
          reason: 'the bar must lay out (button next to the thumbnails)');
      expect(find.text('قارن ($n)'), findsOneWidget);
      expect(cta(t).onPressed, isNotNull);
      expect(find.text('اختر جهازًا آخر للمقارنة'), findsNothing);
      expect(find.byKey(const ValueKey('compare-thumb')), findsNWidgets(n));
      expect(find.byIcon(LucideIcons.x), findsOneWidget);
    });
  }

  testWidgets('tap targets are at least 44 dp, also with large text',
      (t) async {
    await pumpBar(t, 3, width: 320, textScale: 1.3);
    expect(t.takeException(), isNull);
    final button = t.getSize(find.byType(PrimaryButton));
    final x = t.getSize(find.ancestor(
        of: find.byIcon(LucideIcons.x), matching: find.byType(IconButton)));
    expect(button.height, greaterThanOrEqualTo(44));
    expect(button.width, greaterThanOrEqualTo(44));
    expect(x.width, greaterThanOrEqualTo(44));
    expect(x.height, greaterThanOrEqualTo(44));
  });

  testWidgets('X clears the selection (and the stored list)', (t) async {
    final kv = await pumpBar(t, 2);
    await t.tap(find.byIcon(LucideIcons.x));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(PrimaryButton), findsNothing);
    expect(kv.data.containsKey(LocalKeys.compare), isFalse);
  });

  testWidgets('the bar sits below the content and never covers it', (t) async {
    await pumpBar(t, 2);
    final content = t.getRect(find.byKey(const Key('content')));
    final bar = t.getRect(find.byType(CompareTray));
    expect(content.bottom, lessThanOrEqualTo(bar.top));
  });
}
