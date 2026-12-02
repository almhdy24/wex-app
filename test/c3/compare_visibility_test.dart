import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/compare/presentation/compare_controller.dart';
import 'package:wex_app/ui/chip_button.dart';

import 'product_harness.dart';

ProductListItem _item(int id, String type) => ProductListItem(
    id: id,
    slug: 's$id',
    type: type,
    name: 'Device $id',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

void main() {
  testWidgets('laptop: the chip reads exactly قارن (no diacritic)', (t) async {
    await pumpDetail(t, testProduct(type: 'laptop'));
    expect(find.text('قارن'), findsOneWidget);
    expect(find.text('قارِن'), findsNothing);
    expect(find.byType(ChipButton), findsNWidgets(3));
  });

  for (final type in ['phone', 'accessory']) {
    testWidgets('$type: no compare chip, the row keeps two equal chips',
        (t) async {
      await pumpDetail(t, testProduct(type: type));
      expect(find.text('قارن'), findsNothing);
      expect(find.text('قارِن'), findsNothing);
      final chips = find.byType(ChipButton);
      expect(chips, findsNWidgets(2));
      expect(t.getSize(chips.at(0)).width,
          closeTo(t.getSize(chips.at(1)).width, 0.5));
    });
  }

  group('compare logic', () {
    CompareController make() => CompareController(MemoryKeyValueStore());

    test('only laptops can be added', () {
      final c = make();
      expect(c.toggle(_item(1, 'phone')), CompareToggle.unsupported);
      expect(c.toggle(_item(2, 'accessory')), CompareToggle.unsupported);
      expect(c.state, isEmpty);
      expect(c.toggle(_item(3, 'laptop')), CompareToggle.added);
      expect(c.state.map((e) => e.id), [3]);
    });

    test('a stored phone from an older version is dropped on restore',
        () async {
      final kv = MemoryKeyValueStore();
      await kv.write(LocalKeys.compare,
          '[${_json(_item(1, 'phone'))},${_json(_item(2, 'laptop'))}]');
      final c = CompareController(kv);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(c.state.map((e) => e.id), [2]);
    });
  });
}

String _json(ProductListItem p) => jsonEncode(p.toJson());
