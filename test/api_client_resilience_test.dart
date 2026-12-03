import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/swr_cache.dart';

import 'support/harness.dart';

Object _ok(Object data) => {'success': true, 'message': '', 'data': data};

DioException _down(RequestOptions o) =>
    DioException(requestOptions: o, type: DioExceptionType.connectionError);

ApiClient _client(ScriptedAdapter a,
    {SwrCache? cache, List<Duration>? backoff}) {
  final dio = Dio(BaseOptions(
    baseUrl: 'https://example.test/api/v1',
    validateStatus: (_) => true,
  ))
    ..httpClientAdapter = a;
  return ApiClient(
      dio: dio, cache: cache, jitter: 0, retryBackoff: backoff ?? _fast);
}

const _fast = [
  Duration(milliseconds: 1),
  Duration(milliseconds: 1),
  Duration(milliseconds: 1),
];

/// Yields to the event loop (no wall-clock wait) until [done] holds, so a slow CI box cannot flake
/// the background-refresh assertions. Bounded: a real failure still fails on the expect after it.
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('timeouts', () {
    test('the default client uses 15 s connect, 20 s send, 30 s receive', () {
      final c = ApiClient();
      expect(c.dio.options.connectTimeout, const Duration(seconds: 15));
      expect(c.dio.options.sendTimeout, const Duration(seconds: 20));
      expect(c.dio.options.receiveTimeout, const Duration(seconds: 30));
    });
  });

  group('retry policy', () {
    test('an idempotent GET is retried 3 times at 1 s, 3 s, 8 s, then fails',
        () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => throw _down(o));
        final c = _client(a, backoff: ApiClient.defaultBackoff);
        Object? error;
        unawaited(c.get('/orders').then<void>((_) {}, onError: (Object e) {
          error = e;
        }));
        fa.elapse(const Duration(milliseconds: 50));
        expect(a.requests.length, 1);
        fa.elapse(const Duration(milliseconds: 1000));
        expect(a.requests.length, 2);
        fa.elapse(const Duration(milliseconds: 3000));
        expect(a.requests.length, 3);
        fa.elapse(const Duration(milliseconds: 8000));
        expect(a.requests.length, 4);
        fa.elapse(const Duration(milliseconds: 50));
        expect(error, isA<ApiException>());
        expect((error! as ApiException).failure, isA<NetworkFailure>());
        fa.elapse(const Duration(seconds: 30));
        expect(a.requests.length, 4, reason: 'three retries only');
      });
    });

    test('a GET that succeeds on the second try returns its data', () async {
      final a = ScriptedAdapter((o, n) async =>
          n == 1 ? throw _down(o) : ScriptedAdapter.json(200, _ok({'v': 1})));
      final c = _client(a);
      final env = await c.get('/orders');
      expect(env.data, {'v': 1});
      expect(a.requests.length, 2);
    });

    for (final method in ['POST', 'PUT', 'PATCH', 'DELETE']) {
      test('$method is NEVER retried (orders and payments are POSTs)',
          () async {
        final a = ScriptedAdapter((o, n) async => throw _down(o));
        final c = _client(a);
        await expectLater(c.request(method, '/orders', body: {'x': 1}),
            throwsA(isA<ApiException>()));
        expect(a.requests.length, 1);
      });
    }

    test('a POST that times out is not repeated either', () async {
      final a = ScriptedAdapter((o, n) async => throw DioException(
          requestOptions: o, type: DioExceptionType.receiveTimeout));
      await expectLater(
          _client(a).post('/orders', body: {}), throwsA(isA<ApiException>()));
      expect(a.requests.length, 1);
    });

    test('a 422 is never retried, a GET 503 is', () async {
      final a422 = ScriptedAdapter((o, n) async => ScriptedAdapter.json(422, {
            'success': false,
            'error': {'code': 'VALIDATION_FAILED'}
          }));
      await expectLater(
          _client(a422).get('/orders'), throwsA(isA<ApiException>()));
      expect(a422.requests.length, 1);

      final a503 = ScriptedAdapter((o, n) async => n < 3
          ? ScriptedAdapter.json(503, {'success': false})
          : ScriptedAdapter.json(200, _ok(1)));
      final env = await _client(a503).get('/orders');
      expect(env.data, 1);
      expect(a503.requests.length, 3);
    });
  });

  group('load tracking for the network monitor', () {
    test('start and end are reported per request, with ok only for 2xx', () {
      fakeAsync((fa) {
        final gate = Completer<ResponseBody>();
        var first = true;
        final a = ScriptedAdapter((o, n) {
          if (first) {
            first = false;
            return gate.future;
          }
          return Future.value(ScriptedAdapter.json(422, {'success': false}));
        });
        final c = _client(a);
        final started = <Object>[];
        final ended = <bool>[];
        c.onLoadStart = () {
          final t = Object();
          started.add(t);
          return t;
        };
        c.onLoadEnd = (t, {required ok}) => ended.add(ok);
        var failed = 0;
        c.onRequestFailed = () => failed++;
        unawaited(c.get('/orders').then((_) {}));
        fa.elapse(const Duration(seconds: 30));
        expect(started, hasLength(1));
        expect(ended, isEmpty, reason: 'still running: nothing reported');
        gate.complete(ScriptedAdapter.json(200, _ok(1)));
        fa.elapse(const Duration(milliseconds: 50));
        expect(ended, [true]);
        unawaited(c.get('/orders').then((_) {}, onError: (_) {}));
        fa.elapse(const Duration(milliseconds: 50));
        expect(ended, [true, false], reason: 'a 422 is not ok');
        expect(failed, 0, reason: 'an API error is not a network failure');
      });
    });
  });

  group('stale-while-revalidate for catalogue GETs', () {
    test('first load goes to the network, then the cache answers', () async {
      final now = DateTime(2026, 12, 1, 10);
      final cache = SwrCache(now: () => now);
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(200, _ok({'n': n})));
      final c = _client(a, cache: cache);
      var revalidated = 0;
      c.onRevalidated = () => revalidated++;
      expect((await c.get('/products/hp-440')).data, {'n': 1});
      expect((await c.get('/products/hp-440')).data, {'n': 1});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(a.requests.length, 1, reason: 'fresh: no request');
      expect(revalidated, 0, reason: 'fresh: no background refresh either');
    });

    test('refresh: true skips the cached copy and asks the network', () async {
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(200, _ok({'n': n})));
      final c = _client(a);
      await c.get('/products');
      expect((await c.get('/products', refresh: true)).data, {'n': 2});
      expect(a.requests.length, 2);
    });

    test('stale content is shown at once and refreshed behind', () async {
      var now = DateTime(2026, 12, 1, 10);
      final cache = SwrCache(now: () => now);
      final gate = Completer<void>();
      final a = ScriptedAdapter((o, n) async {
        if (n > 1) await gate.future;
        return ScriptedAdapter.json(200, _ok({'n': n}));
      });
      final c = _client(a, cache: cache);
      var revalidated = 0;
      c.onRevalidated = () => revalidated++;
      await c.get('/products');
      now = now.add(const Duration(minutes: 10));
      final stale =
          await c.get('/products'); // returns without waiting for the gate
      expect(stale.data, {'n': 1});
      await _until(() => a.requests.length == 2);
      expect(a.requests.length, 2);
      expect(revalidated, 0);
      gate.complete();
      await _until(() => revalidated > 0);
      expect(revalidated, 1);
      expect((await c.get('/products')).data, {'n': 2});
    });

    test('offline with a stale copy: the copy is shown, no error', () async {
      var now = DateTime(2026, 12, 1, 10);
      final cache = SwrCache(now: () => now);
      final a = ScriptedAdapter((o, n) async =>
          n == 1 ? ScriptedAdapter.json(200, _ok({'n': 1})) : throw _down(o));
      final c = _client(a, cache: cache);
      await c.get('/shop');
      now = now.add(const Duration(hours: 2));
      expect((await c.get('/shop')).data, {'n': 1});
    });

    test('nothing cached and offline: the failure surfaces', () async {
      final a = ScriptedAdapter((o, n) async => throw _down(o));
      await expectLater(_client(a).get('/shop'), throwsA(isA<ApiException>()));
    });

    test('account, cart, orders and cursor pages are never cached', () async {
      for (final path in [
        '/orders',
        '/cart/quote',
        '/me',
        '/notifications',
        '/products?cursor=abc',
        '/auth/refresh',
      ]) {
        final a = ScriptedAdapter(
            (o, n) async => ScriptedAdapter.json(200, _ok({'n': n})));
        final c = _client(a);
        await c.get(path);
        await c.get(path);
        expect(a.requests.length, 2, reason: path);
      }
    });

    test('a POST never touches the cache', () async {
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(200, _ok({'n': n})));
      final c = _client(a);
      await c.post('/products', body: {});
      await c.post('/products', body: {});
      expect(a.requests.length, 2);
    });
  });
}
