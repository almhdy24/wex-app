import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/data_saver.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/image_variants.dart';
import 'package:wex_app/features/account/presentation/data_saver_tile.dart';

import 'support/harness.dart';

const _ref = ImageRef(
  path: '/uploads/p/full.jpg',
  thumbPath: '/uploads/p/thumb.jpg',
  cardPath: '/uploads/p/card.jpg',
  variants: ImageVariants(
      w480: '/uploads/p/w480.webp',
      w960: '/uploads/p/w960.webp',
      w1600: '/uploads/p/w1600.webp',
      cardWebp: '/uploads/p/card.webp'),
);

void main() {
  tearDown(() => ImageRef.dataSaver = false);

  test('off: lists use the card variant, the gallery the 960 one', () {
    expect(_ref.card, endsWith('/card.webp'));
    expect(_ref.display, endsWith('/w960.webp'));
    expect(_ref.full, endsWith('/w1600.webp'));
  });

  test('on: every use picks the smallest variant', () {
    ImageRef.dataSaver = true;
    expect(_ref.card, endsWith('/w480.webp'));
    expect(_ref.display, endsWith('/w480.webp'));
    expect(_ref.full, endsWith('/w480.webp'));
  });

  test('on, without variants: falls back to the small JPEG, then the original',
      () {
    ImageRef.dataSaver = true;
    expect(const ImageRef(path: '/a.jpg', thumbPath: '/t.jpg').card,
        endsWith('/t.jpg'));
    expect(const ImageRef(path: '/a.jpg').card, endsWith('/a.jpg'));
  });

  test('the choice is persisted, applied at start, and stops prefetch',
      () async {
    final store = MemoryKeyValueStore();
    final c = DataSaverController(store);
    await Future<void>.delayed(Duration.zero);
    expect(c.state, isFalse);
    expect(c.allowsPrefetch, isTrue);
    await c.set(true);
    expect(store.data[LocalKeys.dataSaver], '1');
    expect(ImageRef.dataSaver, isTrue);
    expect(c.allowsPrefetch, isFalse);

    ImageRef.dataSaver = false;
    final restarted = DataSaverController(store);
    await Future<void>.delayed(Duration.zero);
    expect(restarted.state, isTrue);
    expect(ImageRef.dataSaver, isTrue, reason: 'applied after a restart');
  });

  test('it is a device setting: sign-out does not clear it', () async {
    final store = MemoryKeyValueStore({LocalKeys.dataSaver: '1'});
    await clearLocalData(store);
    await clearLocalData(store, deletion: true);
    expect(store.data[LocalKeys.dataSaver], '1');
  });

  testWidgets('the Account switch shows the label and flips the setting',
      (t) async {
    final store = MemoryKeyValueStore();
    await pumpScreen(
      t,
      const Scaffold(body: DataSaverTile()),
      overrides: [keyValueStoreProvider.overrideWithValue(store)],
    );
    expect(find.text('توفير البيانات'), findsOneWidget);
    await t.tap(find.byKey(const Key('data-saver-switch')));
    await t.pump();
    expect(ImageRef.dataSaver, isTrue);
    expect(store.data[LocalKeys.dataSaver], '1');
  });
}
