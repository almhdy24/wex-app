import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/core/utils/ttl_cache.dart';
import 'package:wex_app/data/models/catalog_meta.dart';
import 'package:wex_app/data/models/product.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/catalog/data/api_product_listing_repository.dart';
import 'package:wex_app/features/catalog/domain/catalog_query.dart';
import 'package:wex_app/features/catalog/domain/facets.dart';
import 'package:wex_app/features/catalog/domain/product_listing_repository.dart';
import 'package:wex_app/features/catalog/presentation/catalog_controller.dart';
import 'package:wex_app/features/catalog/presentation/catalog_screen.dart';
import 'package:wex_app/features/catalog/presentation/filter_sheet.dart';
import 'package:wex_app/features/search/data/search_data.dart';
import 'package:wex_app/features/search/domain/search_models.dart';
import 'package:wex_app/features/search/presentation/no_results.dart';
import 'package:wex_app/features/search/presentation/search_controllers.dart';

import '../support/harness.dart';

ProductListItem item(int id) => ProductListItem(
    id: id,
    slug: 's$id',
    type: 'laptop',
    name: 'HP $id',
    condition: 'new',
    priceSdg: 1000,
    stockStatus: StockStatus.inStock);

class FakeListing implements ProductListingRepository {
  final calls = <(CatalogQuery, String?)>[];
  final refreshes = <bool>[];
  final List<Future<CursorPage> Function(CatalogQuery, String?)> script = [];
  @override
  Future<CursorPage> list(CatalogQuery query,
      {String? cursor, int limit = 20, bool refresh = false}) {
    calls.add((query, cursor));
    refreshes.add(refresh);
    return script.removeAt(0)(query, cursor);
  }

  Facets facetsResult = Facets.empty;
  @override
  Future<Facets> facets(CatalogQuery query) async => facetsResult;
}

CursorPage page(List<int> ids, {String? next, int? total}) =>
    CursorPage([for (final i in ids) item(i)], next, next != null, total);

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('CatalogQuery to API params', () {
    test('base filters, sort and cursor paging', () {
      const q = CatalogQuery(
          search: 'لابتوب hp',
          type: 'laptop',
          brand: 'hp',
          condition: 'new',
          minPriceSdg: 1000,
          maxPriceSdg: 5000,
          inStock: true,
          sort: 'price_asc');
      final qs = q.listQuery(cursor: 'abc=', limit: 20);
      final parsed = Uri.splitQueryString(qs);
      expect(parsed['q'], 'لابتوب hp');
      expect(parsed['type'], 'laptop');
      expect(parsed['brand'], 'hp');
      expect(parsed['condition'], 'new');
      expect(parsed['min_price_sdg'], '1000');
      expect(parsed['max_price_sdg'], '5000');
      expect(parsed['in_stock'], '1');
      expect(parsed['sort'], 'price_asc');
      expect(parsed['limit'], '20');
      expect(parsed['cursor'], 'abc=');
    });

    test('spec facets become spec[key][]=v and spec[key][min]', () {
      const q = CatalogQuery(spec: {
        'ram': SpecSelection(values: {'16', '8'}),
        'screen_size': SpecSelection(min: 13, max: 15.6),
        'empty': SpecSelection(),
      });
      final qs = q.facetsQuery();
      expect(
          qs.split('&'),
          containsAllInOrder([
            'spec%5Bram%5D%5B%5D=16',
            'spec%5Bram%5D%5B%5D=8',
          ]));
      expect(qs, contains('spec%5Bscreen_size%5D%5Bmin%5D=13'));
      expect(qs, contains('spec%5Bscreen_size%5D%5Bmax%5D=15.6'));
      expect(qs, isNot(contains('empty')));
      // facets never carry sort or paging
      expect(qs, isNot(contains('sort')));
      expect(qs, isNot(contains('limit')));
    });

    test('active filters, removal and clear', () {
      const q = CatalogQuery(
          search: 'x',
          type: 'laptop',
          brand: 'hp',
          inStock: true,
          minPriceSdg: 5,
          spec: {
            'ram': SpecSelection(values: {'8', '16'}),
            'size': SpecSelection(min: 1, max: 2),
          });
      expect(q.activeFilters.map((f) => f.id), [
        'brand',
        'price',
        'stock',
        'spec:ram:16',
        'spec:ram:8',
        'spec:size',
      ]);
      expect(q.activeCount, 6);
      final r = q.without('spec:ram:8').without('spec:size').without('brand');
      expect(r.spec['ram']!.values, {'16'});
      expect(r.spec.containsKey('size'), isFalse);
      expect(r.brand, isNull);
      expect(r.without('spec:ram:16').spec, isEmpty);
      final cleared = q.clearFilters();
      expect(cleared.activeCount, 0);
      expect(cleared.search, 'x');
      expect(cleared.type, 'laptop');
    });

    test('equal selections are equal (provider key)', () {
      const a = CatalogQuery(spec: {
        'ram': SpecSelection(values: {'8', '16'})
      });
      const b = CatalogQuery(spec: {
        'ram': SpecSelection(values: {'16', '8'})
      });
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  test('facets parse: options with counts, numeric buckets, unusable dropped',
      () {
    final f = parseFacets({
      'total': 42,
      'facets': [
        {
          'key': 'ram',
          'label': 'الرام',
          'type': 'select',
          'unit': 'GB',
          'options': [
            {'value': '8', 'label': '8', 'count': 20, 'selected': false},
            {'value': '16', 'label': '16', 'count': 5, 'selected': true},
          ]
        },
        {
          'key': 'size',
          'label': 'الشاشة',
          'type': 'number',
          'range': {
            'min': 13,
            'max': 17,
            'buckets': [
              {'min': 13, 'max': 15, 'count': 4}
            ]
          }
        },
        {'key': 'empty', 'label': 'x', 'type': 'select', 'options': []},
      ]
    });
    expect(f.total, 42);
    expect(f.fields.map((e) => e.key), ['ram', 'size']);
    expect(f.field('ram')!.options.last.count, 5);
    expect(f.field('size')!.isRange, isTrue);
    expect(
        bucketLabel(f.field('size')!.buckets.single, 'بوصة'), '13 - 15 بوصة');
  });

  group('CatalogController cursor paging', () {
    test('load more follows the cursor and drops duplicates', () async {
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async => page([1, 2], next: 'c1', total: 4),
          (q, c) async => page([2, 3], next: null),
        ]);
      final c = CatalogController(repo, const CatalogQuery());
      await settle();
      expect(c.state.items.map((e) => e.id), [1, 2]);
      expect(c.state.hasMore, isTrue);
      expect(c.state.total, 4);
      await c.loadMore();
      expect(repo.calls[1].$2, 'c1');
      expect(c.state.items.map((e) => e.id), [1, 2, 3]);
      expect(c.state.hasMore, isFalse);
      await c.loadMore(); // no more: no request
      expect(repo.calls.length, 2);
    });

    test('a stale cursor restarts from the first page', () async {
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async => page([1, 2], next: 'old', total: 9),
          (q, c) async =>
              throw const ApiException(ValidationFailure('x', fields: {
                'cursor': ['bad']
              })),
          (q, c) async => page([7, 8], next: 'new', total: 9),
        ]);
      final c = CatalogController(repo, const CatalogQuery());
      await settle();
      await c.loadMore();
      expect(repo.calls.map((e) => e.$2), [null, 'old', null]);
      expect(repo.refreshes.last,
          isTrue); // the restart must not reuse a cached page
      expect(c.state.items.map((e) => e.id), [7, 8]);
      expect(c.state.moreError, isNull);
      expect(c.state.nextCursor, 'new');
    });

    test('another failure keeps the list and offers a retry', () async {
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async => page([1], next: 'c1'),
          (q, c) async => throw const ApiException(NetworkFailure()),
          (q, c) async => page([2]),
        ]);
      final c = CatalogController(repo, const CatalogQuery());
      await settle();
      await c.loadMore();
      expect(c.state.items.length, 1);
      expect(c.state.moreError, isA<NetworkFailure>());
      await c.loadMore();
      expect(c.state.items.length, 2);
      expect(c.state.moreError, isNull);
    });

    test('changing the query restarts and ignores the older answer', () async {
      var n = 0;
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async {
            n++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return page([1]);
          },
          (q, c) async => page([5, 6], total: 2),
        ]);
      final c = CatalogController(repo, const CatalogQuery());
      c.setSort('price_asc');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(n, 1);
      expect(c.state.items.map((e) => e.id), [5, 6]);
      expect(c.state.query.sort, 'price_asc');
    });

    test('clearFilters keeps search and type', () async {
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async => page([1]),
          (q, c) async => page([1]),
        ]);
      final c = CatalogController(
          repo, const CatalogQuery(search: 'hp', type: 'laptop', brand: 'hp'));
      await settle();
      c.clearFilters();
      await settle();
      expect(repo.calls.last.$1.brand, isNull);
      expect(repo.calls.last.$1.search, 'hp');
    });
  });

  group('listing repository cache', () {
    ApiClient clientWith(ScriptedAdapter a) {
      final dio = Dio(BaseOptions(baseUrl: 'https://x.test/api/v1'))
        ..httpClientAdapter = a;
      return ApiClient(dio: dio);
    }

    ScriptedAdapter adapter() =>
        ScriptedAdapter((o, n) async => ScriptedAdapter.json(200, {
              'success': true,
              'message': '',
              'data': [item(n).toJson()],
              'meta': {'next_cursor': 'c$n', 'has_more': true, 'total': 5},
            }));

    test('first pages are cached for a minute, refresh and cursors are not',
        () async {
      final a = adapter();
      final repo = ApiProductListingRepository(clientWith(a));
      const q = CatalogQuery(type: 'laptop');
      final p1 = await repo.list(q);
      await repo.list(q);
      expect(a.requests.length, 1);
      await repo.list(q, refresh: true);
      expect(a.requests.length, 2);
      await repo.list(q, cursor: p1.nextCursor);
      await repo.list(q, cursor: p1.nextCursor);
      expect(a.requests.length, 4);
      expect(a.requests.last.uri.queryParameters['cursor'], 'c1');
      expect(a.requests.first.uri.queryParameters['limit'], '20');
      await repo.list(const CatalogQuery(type: 'phone'));
      expect(a.requests.length, 5);
    });

    test('facets are cached per selection', () async {
      final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(200, {
            'success': true,
            'message': '',
            'data': {'total': 1, 'facets': []}
          }));
      final repo = ApiProductListingRepository(clientWith(a));
      await repo.facets(const CatalogQuery());
      await repo.facets(const CatalogQuery());
      await repo.facets(const CatalogQuery(brand: 'hp'));
      expect(a.requests.length, 2);
      expect(a.requests.last.uri.queryParameters['brand'], 'hp');
    });
  });

  group('recent searches', () {
    test('newest first, no duplicates, capped, short terms ignored', () {
      var l = <String>[];
      l = addRecentSearch(l, 'hp');
      l = addRecentSearch(l, 'Dell  XPS');
      l = addRecentSearch(l, 'HP');
      l = addRecentSearch(l, 'a');
      expect(l, ['HP', 'Dell XPS']);
      for (var i = 0; i < 12; i++) {
        l = addRecentSearch(l, 'term $i');
      }
      expect(l.length, 8);
      expect(l.first, 'term 11');
    });

    test('store persists and clears', () async {
      final kv = MemoryKeyValueStore();
      final s = RecentSearchesStore(kv);
      await s.add('hp');
      await s.add('dell');
      expect(await s.read(), ['dell', 'hp']);
      expect(await s.remove('dell'), ['hp']);
      await s.clear();
      expect(await s.read(), isEmpty);
    });
  });

  group('TtlCache and ResumeThrottle', () {
    test('entries expire and failures are not cached', () async {
      var now = DateTime(2026, 1, 1);
      final c = TtlCache<String, int>(
          ttl: const Duration(seconds: 60), now: () => now);
      var loads = 0;
      Future<int> load() async => ++loads;
      expect(await c.getOrLoad('a', load), 1);
      expect(await c.getOrLoad('a', load), 1);
      now = now.add(const Duration(seconds: 61));
      expect(await c.getOrLoad('a', load), 2);
      await expectLater(c.getOrLoad('b', () async => throw StateError('x')),
          throwsStateError);
      expect(c.get('b'), isNull);
    });

    test('resume refresh at most once a minute', () {
      var now = DateTime(2026, 1, 1);
      final g = ResumeThrottle(now: () => now);
      expect(g.allow(), isTrue);
      now = now.add(const Duration(seconds: 30));
      expect(g.allow(), isFalse);
      now = now.add(const Duration(seconds: 31));
      expect(g.allow(), isTrue);
    });
  });

  group('suggestions (debounced)', () {
    testWidgets('one request per pause, two characters minimum, stale dropped',
        (t) async {
      final asked = <String>[];
      final repo = _SugRepo(asked);
      final c = SuggestionsController(repo);
      c.onChanged('h');
      await t.pump(const Duration(milliseconds: 400));
      expect(asked, isEmpty);
      c.onChanged('hp');
      await t.pump(const Duration(milliseconds: 100));
      c.onChanged('hp p');
      await t.pump(const Duration(milliseconds: 100));
      c.onChanged('hp pro');
      await t.pump(const Duration(milliseconds: 299));
      expect(asked, isEmpty);
      await t.pump(const Duration(milliseconds: 2));
      expect(asked, ['hp pro']);
      expect(c.state.suggestions.products.single.name, 'result hp pro');
      c.onChanged('x');
      expect(c.state.suggestions.isEmpty, isTrue);
      c.dispose();
    });

    testWidgets('a failing request shows no suggestions and no error',
        (t) async {
      final c = SuggestionsController(_SugRepo([], fail: true));
      c.onChanged('hp');
      await t.pump(const Duration(milliseconds: 350));
      expect(c.state.loading, isFalse);
      expect(c.state.suggestions.isEmpty, isTrue);
      c.dispose();
    });
  });

  group('catalog screen search', () {
    testWidgets('focus shows recent searches, a tap searches and remembers it',
        (t) async {
      final repo = FakeListing()
        ..script.addAll([
          (q, c) async => page([1], total: 1),
          (q, c) async => page([2], total: 1),
        ]);
      final kv = MemoryKeyValueStore({
        LocalKeys.recentSearches: jsonEncode(['dell']),
      });
      await pumpScreen(t, const CatalogScreen(), overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        productListingRepositoryProvider.overrideWithValue(repo),
        searchRepositoryProvider.overrideWithValue(_SugRepo([])),
        keyValueStoreProvider.overrideWithValue(kv),
        promotionsProvider.overrideWith((ref, p) async => const []),
        brandsProvider.overrideWith((ref) async => const <Brand>[]),
      ]);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('dell'), findsNothing);
      await t.tap(find.byType(TextField));
      await t.pump(const Duration(milliseconds: 100));
      await t
          .pump(const Duration(milliseconds: 100)); // the stored list arrives
      expect(find.text(Ar.searchRecent), findsOneWidget);
      await t.tap(find.text('dell'));
      await t.pump(const Duration(milliseconds: 100));
      expect(repo.calls.last.$1.search, 'dell');
      expect(find.text(Ar.searchRecent),
          findsNothing); // panel closed, results back
      expect(jsonDecode(kv.data[LocalKeys.recentSearches]!), ['dell']);
      expect(t.takeException(), isNull);
    });

    testWidgets('typing shows suggestions after the debounce, not before',
        (t) async {
      final asked = <String>[];
      final repo = FakeListing()
        ..script.add((q, c) async => page([1], total: 1));
      await pumpScreen(t, const CatalogScreen(), overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        productListingRepositoryProvider.overrideWithValue(repo),
        searchRepositoryProvider.overrideWithValue(_SugRepo(asked)),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        promotionsProvider.overrideWith((ref, p) async => const []),
        brandsProvider.overrideWith((ref) async => const <Brand>[]),
      ]);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.byType(TextField));
      await t.enterText(find.byType(TextField), 'hp pro');
      await t.pump(const Duration(milliseconds: 200));
      expect(asked, isEmpty);
      await t.pump(const Duration(milliseconds: 150));
      expect(asked, ['hp pro']);
      expect(find.text('result hp pro'), findsOneWidget);
      expect(repo.calls.length, 1); // typing never ran a list search
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('filter sheet fits 320x568 with the keyboard up at scale 1.3',
      (t) async {
    useSmallPhoneWithKeyboard(t);
    final repo = FakeListing()
      ..facetsResult = parseFacets({
        'total': 9,
        'facets': [
          {
            'key': 'ram',
            'label': 'الرام',
            'type': 'select',
            'unit': 'GB',
            'options': [
              {'value': '8', 'label': '8', 'count': 20},
              {'value': '16', 'label': '16', 'count': 5},
            ]
          }
        ]
      });
    CatalogQuery? applied;
    await pumpScreen(
      t,
      Scaffold(
        resizeToAvoidBottomInset:
            false, // a bottom sheet is not resized by the keyboard
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 511),
            child: FilterSheet(
                query: const CatalogQuery(), onApply: (q) => applied = q),
          ),
        ),
      ),
      overrides: [
        productListingRepositoryProvider.overrideWithValue(repo),
        brandsProvider.overrideWith(
            (ref) async => const [Brand(id: 1, name: 'HP', slug: 'hp')]),
      ],
    );
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    expect(find.text('الرام (GB)'), findsOneWidget);
    // Focus the max price field: the keyboard is already up, nothing overflows, apply stays reachable.
    final fields = find.byType(TextField);
    await t.ensureVisible(fields.last);
    await t.tap(fields.last);
    await t.enterText(fields.last, '5000');
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('8 (20)'));
    await t.tap(find.text('8 (20)'));
    await t.pump();
    final apply = find.text('عرض النتائج');
    expect(apply.hitTestable(), findsOneWidget);
    await t.tap(apply);
    expect(applied!.maxPriceSdg, 5000);
    expect(applied!.spec['ram']!.values, {'8'});
  });

  group('no results', () {
    testWidgets('category links and WhatsApp with the number from app-config',
        (t) async {
      String? picked;
      await pumpScreen(
        t,
        Scaffold(
          body: NoResults(
              search: 'xyz',
              hasFilters: true,
              onClearFilters: () {},
              onCategory: (c) => picked = c),
        ),
        overrides: [
          appConfigProvider.overrideWith((ref) => _CfgController('0912345678')),
        ],
      );
      expect(find.text('حواسيب'), findsOneWidget);
      expect(find.text('هواتف'), findsOneWidget);
      expect(find.text('ملحقات'), findsOneWidget);
      expect(find.text(Ar.contactWhatsapp), findsOneWidget);
      expect(find.text('مسح التصفية'), findsOneWidget);
      await t.tap(find.text('هواتف'));
      expect(picked, 'phone');
    });

    testWidgets('no WhatsApp button without a number', (t) async {
      await pumpScreen(
        t,
        Scaffold(
          body: NoResults(
              search: '',
              hasFilters: false,
              onClearFilters: () {},
              onCategory: (_) {}),
        ),
        overrides: [
          appConfigProvider.overrideWith((ref) => _CfgController('')),
        ],
      );
      expect(find.text(Ar.contactWhatsapp), findsNothing);
      expect(find.text('حواسيب'), findsOneWidget);
    });
  });
}

class _SugRepo implements SearchRepository {
  final List<String> asked;
  final bool fail;
  _SugRepo(this.asked, {this.fail = false});
  @override
  Future<Suggestions> suggestions(String query) async {
    asked.add(query);
    if (fail) throw const ApiException(NetworkFailure());
    return Suggestions(
        products: [SuggestedProduct(1, 's', 'result $query', 'laptop')]);
  }
}

class _CfgRepo extends AppConfigRepository {
  final AppConfig cfg;
  _CfgRepo(String whatsapp)
      : cfg = AppConfig(whatsappNumber: whatsapp, loaded: true);
  @override
  Future<AppConfig> cached() async => cfg;
  @override
  Future<AppConfig> load() async => cfg;
}

class _CfgController extends AppConfigController {
  _CfgController(String whatsapp) : super(_CfgRepo(whatsapp));
}
