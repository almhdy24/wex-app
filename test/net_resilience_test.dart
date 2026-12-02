import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/connectivity_service.dart';
import 'package:wex_app/core/network/swr_cache.dart';

import 'support/harness.dart';

Object _ok(Object data) => {'success': true, 'message': '', 'data': data};

ResponseBody _status(int s, {Map<String, List<String>> headers = const {}}) =>
    ScriptedAdapter.json(s, {'success': false, 'message': 'x'},
        headers: headers);

DioException _timeout(RequestOptions o) =>
    DioException(requestOptions: o, type: DioExceptionType.receiveTimeout);

ApiClient _client(ScriptedAdapter a) => ApiClient(
      dio: Dio(BaseOptions(
          baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
        ..httpClientAdapter = a,
      cache: SwrCache(),
      jitter: 0,
    );

/// Runs [call], advances fake time by [by], and returns what came out.
({Object? value, Object? error, bool done}) _run(
    FakeAsync fa, Future<Object?> Function() call, Duration by) {
  Object? value, error;
  var done = false;
  unawaited(call().then<void>((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  }));
  fa.elapse(by);
  return (value: value, error: error, done: done);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GET retries (1 s, 3 s, 8 s)', () {
    test('503 then 200 recovers by itself', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async =>
            n == 1 ? _status(503) : ScriptedAdapter.json(200, _ok({'v': 1})));
        final c = _client(a);
        final r = _run(fa, () => c.get('/orders'), const Duration(seconds: 2));
        expect(r.done, isTrue);
        expect((r.value! as dynamic).data, {'v': 1});
        expect(a.requests.length, 2);
      });
    });

    test('a timeout then 200 recovers', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async =>
            n == 1 ? throw _timeout(o) : ScriptedAdapter.json(200, _ok(1)));
        final c = _client(a);
        final r = _run(fa, () => c.get('/orders'), const Duration(seconds: 2));
        expect(r.done, isTrue);
        expect(r.error, isNull);
        expect(a.requests.length, 2);
      });
    });

    test('502 on every attempt: serverBusy is reported once, not offline', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(502));
        final c = _client(a);
        var busy = 0;
        final reach = <bool>[];
        c.onServerBusy = () => busy++;
        c.onReachability = reach.add;
        final r = _run(fa, () => c.get('/orders'), const Duration(seconds: 20));
        expect(a.requests.length, 4, reason: '1 + 3 retries');
        expect((r.error! as ApiException).failure, isA<ServerFailure>());
        expect(busy, 1);
        expect(reach, isEmpty, reason: 'a gateway answer is not "online"');
      });
    });

    test('Retry-After (seconds) on a 503 sets the pause', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => n == 1
            ? _status(503, headers: {
                'retry-after': ['5']
              })
            : ScriptedAdapter.json(200, _ok(1)));
        final c = _client(a);
        _run(fa, () => c.get('/orders'), const Duration(seconds: 4));
        expect(a.requests.length, 1, reason: 'not before the 5 s it asked');
        fa.elapse(const Duration(seconds: 2));
        expect(a.requests.length, 2);
      });
    });

    test('Retry-After on a 429 within 15 s is honoured', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => n == 1
            ? _status(429, headers: {
                'retry-after': ['12']
              })
            : ScriptedAdapter.json(200, _ok(1)));
        final c = _client(a);
        _run(fa, () => c.get('/orders'), const Duration(seconds: 11));
        expect(a.requests.length, 1);
        fa.elapse(const Duration(seconds: 2));
        expect(a.requests.length, 2);
      });
    });

    test('Retry-After above 15 s is not retried (the wait is surfaced)', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(503, headers: {
              'retry-after': ['120']
            }));
        final c = _client(a);
        final r = _run(fa, () => c.get('/orders'), const Duration(seconds: 60));
        expect(a.requests.length, 1);
        expect(r.error, isA<ApiException>());
      });
    });

    test('backoff carries jitter (80% to 120%)', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(503));
        final c = ApiClient(
          dio: Dio(BaseOptions(
              baseUrl: 'https://example.test/api/v1',
              validateStatus: (_) => true))
            ..httpClientAdapter = a,
          cache: SwrCache(),
          random: _Fixed(0), // lowest draw: -20%
        );
        _run(fa, () => c.get('/orders'), const Duration(milliseconds: 790));
        expect(a.requests.length, 1);
        fa.elapse(const Duration(milliseconds: 20));
        expect(a.requests.length, 2, reason: '0.8 s instead of 1 s');
      });
    });
  });

  group('POST retries only with an Idempotency-Key', () {
    test('without a key: one request, even on 503, but serverBusy is known',
        () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(503));
        final c = _client(a);
        var busy = 0;
        c.onServerBusy = () => busy++;
        final r = _run(fa, () => c.post('/orders', body: {'x': 1}),
            const Duration(seconds: 30));
        expect(a.requests.length, 1);
        expect(r.error, isA<ApiException>());
        expect(busy, 1);
      });
    });

    test('with a key: retried up to 2 times with the SAME key', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(503));
        final c = _client(a);
        final opts = Options(headers: {'Idempotency-Key': 'wex-abc12345'});
        final r = _run(fa, () => c.post('/orders', body: {}, options: opts),
            const Duration(seconds: 30));
        expect(a.requests.length, 3, reason: '1 + 2 retries');
        expect(a.requests.map((o) => o.headers['Idempotency-Key']).toSet(),
            {'wex-abc12345'});
        expect(r.error, isA<ApiException>());
      });
    });

    test('with a key: a timeout then success creates one order', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async =>
            n == 1 ? throw _timeout(o) : ScriptedAdapter.json(200, _ok(1)));
        final c = _client(a);
        final r = _run(
            fa,
            () => c.post('/orders',
                body: {},
                options: Options(headers: {'Idempotency-Key': 'wex-k'})),
            const Duration(seconds: 3));
        expect(r.done && r.error == null, isTrue);
        expect(a.requests.length, 2);
      });
    });

    test('a key never makes a 422 retry', () {
      fakeAsync((fa) {
        final a = ScriptedAdapter((o, n) async => _status(422));
        final c = _client(a);
        _run(
            fa,
            () => c.post('/orders',
                body: {}, options: Options(headers: {'Idempotency-Key': 'k'})),
            const Duration(seconds: 30));
        expect(a.requests.length, 1);
      });
    });

    test('a multipart body is rebuilt for the retry', () {
      fakeAsync((fa) {
        final sizes = <int>[];
        final a = ScriptedAdapter((o, n) async {
          sizes.add((o.data as FormData).length);
          return n == 1 ? _status(503) : ScriptedAdapter.json(200, _ok(1));
        });
        final c = _client(a);
        final form = FormData.fromMap({
          'proof_image':
              MultipartFile.fromBytes(Uint8List(100), filename: 'proof.jpg'),
        });
        final r = _run(
            fa,
            () => c.post('/orders/WEX-1/payment-proof',
                body: form,
                options: Options(headers: {'Idempotency-Key': 'wex-k'})),
            const Duration(seconds: 3));
        expect(r.done && r.error == null, isTrue, reason: '${r.error}');
        expect(a.requests.length, 2);
      });
    });
  });

  group('slow flag', () {
    test('stays up while any request is past 6 s, then clears', () {
      fakeAsync((fa) {
        final gate = Completer<ResponseBody>();
        final a = ScriptedAdapter((o, n) => n == 1
            ? gate.future
            : Future.value(ScriptedAdapter.json(200, _ok(1))));
        final c = _client(a);
        final flags = <bool>[];
        c.onSlow = flags.add;
        unawaited(c.get('/orders').then((_) {}));
        fa.elapse(const Duration(seconds: 7));
        expect(flags.last, isTrue);
        unawaited(c.get('/orders').then((_) {})); // a fast one meanwhile
        fa.elapse(const Duration(milliseconds: 50));
        expect(flags.last, isTrue, reason: 'the slow one is still running');
        gate.complete(ScriptedAdapter.json(200, _ok(1)));
        fa.elapse(const Duration(milliseconds: 50));
        expect(flags.last, isFalse);
      });
    });
  });

  group('ConnectivityService states', () {
    ConnectivityService svc(
            {bool network = true, Future<bool> Function()? probe}) =>
        ConnectivityService(probe ?? () async => false,
            hasNetwork: () async => network, random: Random(1), observe: false);

    test('server busy: network present, API answered 502/503/504', () {
      fakeAsync((fa) {
        final s = svc()..reportResponse();
        s.reportServerBusy();
        expect(s.state.status, NetStatus.serverBusy);
        expect(s.state.degraded, isTrue);
        s.reportResponse(); // a real answer ends it
        expect(s.state.status, NetStatus.online);
        s.dispose();
      });
    });

    test('a probe answered with 503 is serverBusy, not online', () {
      fakeAsync((fa) {
        late ConnectivityService s;
        s = svc(probe: () async {
          s.reportServerBusy();
          return true;
        });
        s.start();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.serverBusy);
        s.dispose();
      });
    });

    test('a request timeout answered by the probe stays online', () {
      fakeAsync((fa) {
        final s = svc(probe: () async => true)..reportResponse();
        s.reportTimeout();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.online);
        s.dispose();
      });
    });

    test('two timeouts in a row (request, then the probe) are serverBusy', () {
      fakeAsync((fa) {
        final s = svc(probe: () => Completer<bool>().future)..reportResponse();
        s.reportTimeout(); // 1: starts a probe that never answers
        fa.elapse(const Duration(seconds: 9)); // 2: the probe times out
        expect(s.state.status, NetStatus.serverBusy);
        s.dispose();
      });
    });

    test('two request timeouts at once are serverBusy', () {
      fakeAsync((fa) {
        final s = svc(probe: () => Completer<bool>().future)..reportResponse();
        s.reportTimeout();
        s.reportTimeout();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.serverBusy);
        s.dispose();
      });
    });

    test('two timeouts with no network interface stay offline', () {
      fakeAsync((fa) {
        final s = svc(network: false, probe: () async => false)..start();
        fa.flushMicrotasks();
        s.reportTimeout();
        s.reportTimeout();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.offline);
        s.dispose();
      });
    });

    test('connect failure (probe false, interface up) is limited', () {
      fakeAsync((fa) {
        final s = svc()..start();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.limited);
        s.dispose();
      });
    });

    test('an answer clears the timeout count', () {
      fakeAsync((fa) {
        final s = svc(probe: () async => true)..reportResponse();
        s.reportTimeout();
        s.reportResponse();
        s.reportTimeout();
        fa.flushMicrotasks();
        expect(s.state.status, NetStatus.online);
        s.dispose();
      });
    });
  });
}

class _Fixed implements Random {
  final double v;
  _Fixed(this.v);
  @override
  double nextDouble() => v;
  @override
  bool nextBool() => false;
  @override
  int nextInt(int max) => 0;
}
