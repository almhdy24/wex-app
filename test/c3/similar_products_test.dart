import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';
import 'package:wex_app/features/product/presentation/sticky_add_bar.dart';

import 'product_harness.dart';

ProductListItem _p(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'Dell Latitude ${5000 + id}',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

Finder _tile(ProductListItem p) => find.text(p.title.full);

Future<FakeProductRepo> _pump(WidgetTester t, List<ProductListItem> items,
    {bool fail = false, int? categoryId = 7, double h = 6000}) async {
  final repo = FakeProductRepo(items, fail: fail);
  await pumpDetail(t, testProduct(categoryId: categoryId),
      h: h, extra: [productRepositoryProvider.overrideWithValue(repo)]);
  return repo;
}

void main() {
  test('similarProducts: no current product, at most six, order kept', () {
    final all = [for (var i = 1; i <= 9; i++) _p(i)];
    final r = similarProducts(all, excludeId: 3);
    expect(r.length, 6);
    expect(r.any((p) => p.id == 3), isFalse);
    expect(r.map((p) => p.id), [1, 2, 4, 5, 6, 7]);
    expect(similarProducts([_p(1)], excludeId: 1), isEmpty);
  });

  testWidgets('same category, current device excluded, six at most', (t) async {
    final repo = await _pump(t, [for (var i = 1; i <= 9; i++) _p(i)]);
    expect(find.text(Ar.similar), findsOneWidget);
    expect(_tile(_p(1)), findsNothing); // id 1 is the current product
    for (var i = 2; i <= 7; i++) {
      expect(_tile(_p(i)), findsOneWidget, reason: 'tile $i');
    }
    expect(_tile(_p(8)), findsNothing);
    expect(repo.queries.single.category, '7');
  });

  testWidgets('nothing in the category: the section is hidden', (t) async {
    await _pump(t, const []);
    expect(find.text(Ar.similar), findsNothing);
  });

  testWidgets('only the current device in the category: hidden', (t) async {
    await _pump(t, [_p(1)]);
    expect(find.text(Ar.similar), findsNothing);
  });

  testWidgets('a failing request hides the section, no error UI', (t) async {
    await _pump(t, [_p(2)], fail: true);
    expect(find.text(Ar.similar), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('no category on the product: no request, no section', (t) async {
    final repo = await _pump(t, [_p(2)], categoryId: null);
    expect(find.text(Ar.similar), findsNothing);
    expect(repo.queries, isEmpty);
  });

  testWidgets(
      'bottom padding: the last content ends one breath (16-32 dp) above the sticky bar, no dead band',
      (t) async {
    await _pump(t, const [], h: 700);
    final pos =
        t.state<ScrollableState>(find.byType(Scrollable).first).position;
    for (var i = 0; i < 4; i++) {
      pos.jumpTo(pos.maxScrollExtent);
      await t.pumpAndSettle();
    }
    // the bar is a Scaffold bottom bar, so the list viewport ends exactly where the bar begins
    final viewport = t.getRect(find.byType(ListView).first);
    final bar = t.getRect(find.byType(StickyAddBar));
    expect(viewport.bottom, lessThanOrEqualTo(bar.top));
    final last = t.getRect(find.byKey(const ValueKey('return-callout')));
    expect(viewport.bottom - last.bottom, inInclusiveRange(16, 32));
  });
}
