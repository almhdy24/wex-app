import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/format/plural.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_envelope.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/stale_data.dart';
import 'package:wex_app/core/network/swr_cache.dart';
import 'package:wex_app/core/network/swr_disk.dart';
import 'package:wex_app/core/widgets/stale_note.dart';

import 'support/harness.dart';

Object _ok(Object data) => {'success': true, 'message': '', 'data': data};
ApiEnvelope _env(Object data) =>
    ApiEnvelope(success: true, message: '', data: data);

ApiClient _client(ScriptedAdapter a, SwrCache cache) => ApiClient(
    dio: Dio(BaseOptions(
        baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
      ..httpClientAdapter = a,
    cache: cache,
    retryBackoff: const [],
    jitter: 0);

DioException _down(RequestOptions o) =>
    DioException(requestOptions: o, type: DioExceptionType.connectionError);

void main() {
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 12, 2, 10));
  SwrCache cache(SwrDisk disk,
          {String version = 'v1',
          int maxBytes = 20 * 1024 * 1024,
          int maxDetails = 30}) =>
      SwrCache(
          disk: disk,
          version: version,
          maxBytes: maxBytes,
          maxDetails: maxDetails,
          now: () => now);

  group('persistence', () {
    test('entries survive a simulated restart with their fetchedAt', () async {
      final disk = MemorySwrDisk();
      final first = cache(disk);
      first.write('g|/shop|', _env({'name': 'Wex'}));
      await first.flush();

      now = now.add(const Duration(minutes: 5));
      final second = cache(disk); // new process, same disk
      final hit = await second.lookup('g|/shop|');
      expect(hit, isNotNull);
      expect(hit!.value.data, {'name': 'Wex'});
      expect(hit.fetchedAt, DateTime.utc(2026, 12, 2, 10));
      expect(hit.fresh, isFalse, reason: '5 minutes old: refresh behind');
    });

    test('a guest file is shared by the signed-in key (catalogue is public)',
        () async {
      final disk = MemorySwrDisk();
      final c = cache(disk);
      c.write('a|/categories|', _env([1]));
      await c.flush();
      expect(await c.diskKeys(), ['g|/categories|']);
      final again = cache(disk);
      expect((await again.lookup('g|/categories|'))!.value.data, [1]);
      expect((await again.lookup('a|/categories|'))!.value.data, [1]);
    });

    test('real files: round trip through the app support folder layout',
        () async {
      final dir = await Directory.systemTemp.createTemp('swr_test');
      addTearDown(() => dir.delete(recursive: true));
      final c1 = cache(FileSwrDisk(() async => Directory('${dir.path}/swr')));
      c1.write('g|/brands|', _env(['a', 'b']));
      await c1.flush();
      final c2 = cache(FileSwrDisk(() async => Directory('${dir.path}/swr')));
      expect((await c2.lookup('g|/brands|'))!.value.data, ['a', 'b']);
    });

    test('corrupt files read as empty, never throw', () async {
      final disk = MemorySwrDisk();
      final c1 = cache(disk);
      c1.write('g|/shop|', _env(1));
      await c1.flush();
      for (final k in disk.files.keys.toList()) {
        if (k != 'index.json') disk.files[k] = '{not json';
      }
      expect(await cache(disk).lookup('g|/shop|'), isNull);
      disk.files['index.json'] = 'garbage';
      expect(await cache(disk).lookup('g|/shop|'), isNull);
    });

    test('a different version key drops everything on disk', () async {
      final disk = MemorySwrDisk();
      final old = cache(disk, version: '1.3.0+v1');
      old.write('g|/shop|', _env(1));
      await old.flush();
      expect(disk.files, isNotEmpty);

      final upgraded = cache(disk, version: '1.4.0+v1');
      expect(await upgraded.lookup('g|/shop|'), isNull);
      expect(disk.files.keys.where((k) => k != 'index.json'), isEmpty,
          reason: 'old entry files are removed, not just ignored');
    });

    test(
        'pull-to-refresh (clear) forces a network read but keeps the disk copy',
        () async {
      final disk = MemorySwrDisk();
      final c = cache(disk);
      c.write('g|/shop|', _env(1));
      await c.flush();
      now = now.add(const Duration(seconds: 1));
      c.clear();
      expect(await c.lookup('g|/shop|'), isNull);
      expect((await c.readOld('g|/shop|'))!.value.data, 1,
          reason: 'still the fallback when the network fails');
    });
  });

  group('limits', () {
    test('byte cap evicts the least recently used entry first', () async {
      final disk = MemorySwrDisk();
      final payload = 'x' * 400;
      final c = cache(disk, maxBytes: 1300); // fits two entries of about 450
      for (final k in ['a', 'b']) {
        c.write('g|/brands|$k', _env(payload));
        now = now.add(const Duration(seconds: 1));
      }
      await c.flush();
      expect((await c.diskKeys()).length, 2);
      // Read "a" so "b" is the least recently used.
      now = now.add(const Duration(seconds: 1));
      await cache(disk, maxBytes: 1300)
          .lookup('g|/brands|a'); // other instance: no memory copy
      final c2 = cache(disk, maxBytes: 1300);
      await c2.lookup('g|/brands|a');
      now = now.add(const Duration(seconds: 1));
      c2.write('g|/brands|c', _env(payload));
      await c2.flush();
      final keys = await c2.diskKeys();
      expect(keys, containsAll(['g|/brands|a', 'g|/brands|c']));
      expect(keys, isNot(contains('g|/brands|b')));
    });

    test('only the last 30 viewed product details are kept (cap is a setting)',
        () async {
      final disk = MemorySwrDisk();
      final c = cache(disk, maxDetails: 3);
      for (var i = 0; i < 5; i++) {
        c.write('g|/products/p$i|', _env({'i': i}));
        now = now.add(const Duration(seconds: 1));
      }
      c.write('g|/products|page=1', _env([])); // a list: not a detail
      await c.flush();
      final keys = await c.diskKeys();
      expect(keys.where((k) => k.contains('/products/p')).toSet(),
          {'g|/products/p2|', 'g|/products/p3|', 'g|/products/p4|'});
      expect(keys, contains('g|/products|page=1'));
    });

    test('the default caps are 20 MB and 30 details', () {
      final c = SwrCache();
      expect(c.maxBytes, 20 * 1024 * 1024);
      expect(c.maxDetails, 30);
    });
  });

  group('what is saved', () {
    test('account, cart, orders and auth GETs never reach the disk', () async {
      final disk = MemorySwrDisk();
      final c = cache(disk);
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(200, _ok({'secret': n})));
      final api = _client(a, c);
      api.dio.options.headers['Authorization'] = 'Bearer t';
      for (final p in [
        '/orders',
        '/orders/WEX-1',
        '/me',
        '/cart/quote',
        '/wishlist',
        '/notifications',
        '/products/p1/user-state',
        '/auth/refresh',
      ]) {
        await api.get(p);
      }
      await api.post('/orders', body: {});
      await c.flush();
      expect(await c.diskKeys(), isEmpty);
      expect(jsonEncode(disk.files), isNot(contains('secret')));
    });

    test('a catalogue GET is saved (home list, shop)', () async {
      final disk = MemorySwrDisk();
      final c = cache(disk);
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(200, _ok({'n': n})));
      final api = _client(a, c);
      await api.get('/shop');
      await api.get('/products', query: {'sort': 'newest', 'per_page': 8});
      await c.flush();
      expect((await c.diskKeys()).length, 2);
    });
  });

  group('cold start and stale line', () {
    test('cold start with no network: home data comes from disk at once',
        () async {
      final disk = MemorySwrDisk();
      final run1 = cache(disk);
      run1.write('g|/products|per_page=8&sort=newest', _env(['hp']));
      await run1.flush();

      now = now.add(const Duration(hours: 3));
      final a = ScriptedAdapter((o, n) async => throw _down(o));
      final api = _client(a, cache(disk));
      DateTime? staleFrom;
      api.onStaleServed = (t) => staleFrom = t;
      final env =
          await api.get('/products', query: {'sort': 'newest', 'per_page': 8});
      expect(env.data, ['hp']);
      for (var i = 0; i < 200 && staleFrom == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(staleFrom, DateTime.utc(2026, 12, 2, 10),
          reason: 'revalidation failed: the screen is told the copy is old');
    });

    test('an old copy (past 24 h) still serves when the network fails',
        () async {
      final disk = MemorySwrDisk();
      final run1 = cache(disk);
      run1.write('g|/shop|', _env({'name': 'Wex'}));
      await run1.flush();
      now = now.add(const Duration(days: 3));
      final api =
          _client(ScriptedAdapter((o, n) async => throw _down(o)), cache(disk));
      DateTime? staleFrom;
      api.onStaleServed = (t) => staleFrom = t;
      expect((await api.get('/shop')).data, {'name': 'Wex'});
      expect(staleFrom, isNotNull);
    });

    test('older than 7 days, or nothing saved: the failure surfaces', () async {
      final disk = MemorySwrDisk();
      final run1 = cache(disk);
      run1.write('g|/shop|', _env(1));
      await run1.flush();
      now = now.add(const Duration(days: 8));
      final api =
          _client(ScriptedAdapter((o, n) async => throw _down(o)), cache(disk));
      await expectLater(api.get('/shop'), throwsA(isA<ApiException>()));
    });

    test('a 422 never falls back to old data', () async {
      final disk = MemorySwrDisk();
      final run1 = cache(disk);
      run1.write('g|/shop|', _env(1));
      await run1.flush();
      now = now.add(const Duration(days: 3));
      final api = _client(
          ScriptedAdapter((o, n) async =>
              ScriptedAdapter.json(422, {'success': false, 'message': 'x'})),
          cache(disk));
      await expectLater(
          api.get('/shop'),
          throwsA(isA<ApiException>()
              .having((e) => e.failure, 'failure', isA<ValidationFailure>())));
    });

    test('fresh network data clears the stale state', () async {
      final s = StaleSince();
      s.served(DateTime.utc(2026, 12, 2, 9));
      s.served(DateTime.utc(2026, 12, 2, 9, 30));
      expect(s.state, DateTime.utc(2026, 12, 2, 9), reason: 'oldest kept');
      s.fresh();
      expect(s.state, isNull);
    });

    testWidgets('the muted line shows the age, and nothing when fresh',
        (t) async {
      final stale = StaleSince();
      await pumpScreen(
        t,
        StaleNote(now: () => DateTime.utc(2026, 12, 2, 10, 5)),
        overrides: [staleSinceProvider.overrideWith((ref) => stale)],
      );
      expect(find.byKey(const Key('stale-note')), findsNothing);
      stale.served(DateTime.utc(2026, 12, 2, 10));
      await t.pump();
      expect(find.text('آخر تحديث قبل 5 دقائق'), findsOneWidget);
      stale.fresh();
      await t.pump();
      expect(find.byKey(const Key('stale-note')), findsNothing);
    });

    test('age wording uses the plural helper', () {
      expect(ageLabel(const Duration(seconds: 40)), 'دقيقة واحدة');
      expect(ageLabel(const Duration(minutes: 2)), 'دقيقتين');
      expect(ageLabel(const Duration(minutes: 5)), '5 دقائق');
      expect(ageLabel(const Duration(minutes: 11)), '11 دقيقةً');
      expect(ageLabel(const Duration(hours: 3)), '3 ساعات');
      expect(ageLabel(const Duration(days: 4)), '4 أيام');
    });
  });
}
