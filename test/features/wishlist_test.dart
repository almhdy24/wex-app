import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/wishlist/data/local_wishlist_store.dart';
import 'package:wex_app/features/wishlist/domain/wishlist_merge.dart';
import 'package:wex_app/features/wishlist/domain/wishlist_repository.dart';
import 'package:wex_app/features/wishlist/presentation/wishlist_controller.dart';
import 'package:wex_app/features/wishlist/presentation/wishlist_heart.dart';

import '../support/harness.dart';

ProductListItem item(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP Probook $id',
    condition: 'new',
    priceSdg: 1000 * id,
    stockStatus: StockStatus.inStock);

class FakeRemote implements WishlistRepository {
  List<ProductListItem> server;
  final calls = <String>[];
  Failure? failAdd; // thrown for every add when set
  final Map<int, Failure> failAddFor = {};
  FakeRemote([this.server = const []]);

  @override
  Future<List<ProductListItem>> fetch() async => [...server];

  @override
  Future<void> add(int id) async {
    calls.add('add $id');
    final f = failAddFor[id] ?? failAdd;
    if (f != null) throw ApiException(f);
    server = [item(id), ...server];
  }

  @override
  Future<void> remove(int id) async {
    calls.add('remove $id');
    server = server.where((e) => e.id != id).toList();
  }
}

void main() {
  group('planWishlistMerge', () {
    test('server items first, guest extras after, no duplicates', () {
      final p = planWishlistMerge(server: [5, 3], local: [3, 9, 9, 1]);
      expect(p.toAdd, [9, 1]);
      expect(p.merged, [5, 3, 9, 1]);
    });
    test('nothing to add when the server has everything', () {
      expect(planWishlistMerge(server: [1, 2], local: [2, 1]).toAdd, isEmpty);
    });
  });

  group('runWishlistMerge', () {
    test('adds sequentially and reports progress', () async {
      final order = <int>[];
      final progress = <String>[];
      final r = await runWishlistMerge(
        toAdd: [1, 2, 3],
        add: (id) async => order.add(id),
        onProgress: (a, left) => progress.add('$a/$left'),
      );
      expect(order, [1, 2, 3]);
      expect(progress, ['1/2', '2/1', '3/0']);
      expect(r.complete, isTrue);
      expect(r.failure, isNull);
    });

    test('stops at the first transport failure and keeps the rest', () async {
      final r = await runWishlistMerge(
        toAdd: [1, 2, 3, 4],
        add: (id) async {
          if (id == 3) throw const ApiException(NetworkFailure());
        },
      );
      expect(r.added, [1, 2]);
      expect(r.remaining, [3, 4]);
      expect(r.failure, isA<NetworkFailure>());
    });

    test('a product that no longer exists is dropped, not retried', () async {
      final r = await runWishlistMerge(
        toAdd: [1, 2, 3],
        add: (id) async {
          if (id == 2) throw const ApiException(NotFoundFailure('x'));
        },
      );
      expect(r.added, [1, 3]);
      expect(r.gone, [2]);
      expect(r.remaining, isEmpty);
    });
  });

  group('WishlistController', () {
    late MemoryKeyValueStore kv;
    late LocalWishlistStore local;
    setUp(() {
      kv = MemoryKeyValueStore();
      local = KeyValueWishlistStore(kv);
    });

    Future<WishlistController> make(FakeRemote remote,
        {required bool signedIn,
        void Function(WishlistMergeResult)? onMerged}) async {
      final c = WishlistController(remote, local,
          signedIn: signedIn, onMerged: onMerged);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      return c;
    }

    test('guest toggles stay on the device', () async {
      final remote = FakeRemote();
      final c = await make(remote, signedIn: false);
      expect(await c.toggle(item(1)), isNull);
      expect(c.state.contains(1), isTrue);
      expect((await local.read()).map((e) => e.id), [1]);
      expect(remote.calls, isEmpty);
      await c.toggle(item(1));
      expect(c.state.contains(1), isFalse);
      expect(await local.read(), isEmpty);
    });

    test('sign-in merge: server first, local cleared once confirmed', () async {
      await local.write([item(7), item(8)]);
      final remote = FakeRemote([item(1)]);
      WishlistMergeResult? report;
      final c = await make(remote, signedIn: true, onMerged: (r) => report = r);
      expect(remote.calls, ['add 7', 'add 8']);
      expect(c.state.items.map((e) => e.id), [1, 7, 8]);
      expect(await local.read(), isEmpty);
      expect(report!.added, [7, 8]);
    });

    test('unconfirmed items stay local and are reported', () async {
      await local.write([item(7), item(8), item(9)]);
      final remote = FakeRemote()..failAddFor[8] = const NetworkFailure();
      WishlistMergeResult? report;
      final c = await make(remote, signedIn: true, onMerged: (r) => report = r);
      expect(c.state.items.map((e) => e.id), [7]);
      expect((await local.read()).map((e) => e.id), [8, 9]);
      expect(mergeReportText(report!), 'تمت إضافة 1، تبقّى 2');
    });

    test('a failed add rolls the heart back', () async {
      final remote = FakeRemote()..failAdd = const ServerFailure('x');
      final c = await make(remote, signedIn: true);
      final f = await c.toggle(item(4));
      expect(f, isA<ServerFailure>());
      expect(c.state.contains(4), isFalse);
    });
  });

  testWidgets('heart toggles, announces its state and keeps a 44px target',
      (t) async {
    final kv = MemoryKeyValueStore();
    final p = item(3);
    await pumpScreen(
      t,
      Scaffold(body: Center(child: WishlistHeart(product: p))),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    final sem = t.getSemantics(find.byType(WishlistHeart));
    expect(sem.label, contains('أضف'));
    expect(t.getSize(find.byType(WishlistHeart)).shortestSide,
        greaterThanOrEqualTo(44));
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);

    await t.tap(find.byType(WishlistHeart));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(t.getSemantics(find.byType(WishlistHeart)).label, contains('أزل'));
    expect(kv.data[LocalKeys.wishlistGuest], isNotNull);

    await t.tap(find.byType(WishlistHeart));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(kv.data[LocalKeys.wishlistGuest], isNull);
  });
}
