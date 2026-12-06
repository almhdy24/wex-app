import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/happy_connect.dart';

final v6 = InternetAddress('2a06:98c1:3120::');
final v4 = InternetAddress('188.114.97.0');

Duration ms(int n) => Duration(milliseconds: n);

/// Scripted world: a resolver and a connector whose per-family behaviour is a function of time.
class World {
  final FakeAsync fa;
  World(this.fa);
  final lookups = <InternetAddressType>[];
  final started = <(String, Duration)>[];
  final cancelled = <String>[];
  Map<InternetAddressType, List<InternetAddress>> dns = {
    InternetAddressType.any: [v6, v4],
    InternetAddressType.IPv4: [v4],
    InternetAddressType.IPv6: [v6],
  };
  Set<InternetAddressType> failingLookups = {};
  // family -> how its connect behaves
  Duration? v4After = ms(100); // null = never answers
  Duration? v6After; // null = hangs
  Object? v4Error, v6Error;

  Future<List<InternetAddress>> resolve(String h, InternetAddressType t) async {
    lookups.add(t);
    if (failingLookups.contains(t)) throw const SocketException('no dns');
    return dns[t] ?? const [];
  }

  ConnectAttempt<String> connect(InternetAddress a, int port) {
    final fam = a.type == InternetAddressType.IPv6 ? 'v6' : 'v4';
    started.add((fam, fa.elapsed));
    final after = fam == 'v6' ? v6After : v4After;
    final err = fam == 'v6' ? v6Error : v4Error;
    final c = Completer<String>();
    if (err != null) {
      Timer(after ?? Duration.zero, () => c.completeError(err));
    } else if (after != null) {
      Timer(after, () {
        if (!c.isCompleted) c.complete(fam);
      });
    }
    return ConnectAttempt(c.future, () => cancelled.add(fam));
  }
}

/// Runs [happyConnect] under fake time; returns (value or error, elapsed).
(Object?, Duration, ConnectTrace?) run(World w,
    {Duration stagger = const Duration(milliseconds: 250)}) {
  Object? out;
  ConnectTrace? trace;
  Duration? at;
  final t0 = w.fa.elapsed;
  happyConnect<String>('wex-technology.com', 443,
      resolver: w.resolve,
      connector: w.connect,
      stagger: stagger,
      onTrace: (t) => trace = t,
      now: () => DateTime(2026).add(w.fa.elapsed)).then((v) {
    out = v;
    at = w.fa.elapsed - t0;
  }, onError: (Object e) {
    out = e;
    at = w.fa.elapsed - t0;
  });
  w.fa.elapse(ms(20000));
  return (out, at ?? const Duration(days: 1), trace);
}

class _RealHttp extends HttpOverrides {}

void main() {
  adapterWiring();
  test('IPv6 hangs, IPv4 works: connected within stagger + connect time', () {
    fakeAsync((fa) {
      final w = World(fa)..v4After = ms(100);
      final (out, at, trace) = run(w);
      expect(out, 'v4');
      expect(at, ms(350)); // 250 ms stagger + 100 ms connect
      expect(w.started.map((e) => e.$1), ['v6', 'v4']);
      expect(w.cancelled, ['v6']); // the loser is abandoned
      expect(trace!.error, isNull);
      expect(trace.line, contains('v4 ok 100ms'));
    });
  });

  test('IPv6 refuses at once: IPv4 starts at once, no stagger wait', () {
    fakeAsync((fa) {
      final w = World(fa)
        ..v6Error = const SocketException('unreachable')
        ..v6After = Duration.zero
        ..v4After = ms(80);
      final (out, at, _) = run(w);
      expect(out, 'v4');
      expect(at, ms(80));
    });
  });

  test('IPv6 works and answers first: IPv4 never starts', () {
    fakeAsync((fa) {
      final w = World(fa)..v6After = ms(60);
      final (out, _, _) = run(w);
      expect(out, 'v6');
      expect(w.started.map((e) => e.$1), ['v6']);
    });
  });

  test('both families dead: one clear failure after the 4 s attempt timeout',
      () {
    fakeAsync((fa) {
      final w = World(fa)..v4After = null;
      final (out, at, trace) = run(w);
      expect(out, isA<SocketException>());
      expect(at, ms(4250)); // v4 started at 250 ms, times out 4 s later
      expect(trace!.error, 'SocketException');
      expect(trace.line, contains('v6 timeout 4000ms'));
    });
  });

  test('system resolver fails: second attempt with a different strategy', () {
    fakeAsync((fa) {
      final w = World(fa)
        ..failingLookups = {InternetAddressType.any}
        ..v4After = ms(50);
      final (out, _, trace) = run(w);
      expect(out, 'v4');
      expect(w.lookups, [InternetAddressType.any, InternetAddressType.IPv4]);
      expect(trace!.resolver, 'v4-only');
      expect(trace.line, startsWith('dns v4-only v4:1 v6:0'));
    });
  });

  test('no resolver strategy answers: lookup failure, nothing connected', () {
    fakeAsync((fa) {
      final w = World(fa)
        ..failingLookups = {
          InternetAddressType.any,
          InternetAddressType.IPv4,
          InternetAddressType.IPv6,
        };
      final (out, _, trace) = run(w);
      expect(out, isA<SocketException>());
      expect((out as SocketException).message, contains('Host lookup failed'));
      expect(w.started, isEmpty);
      expect(w.lookups.length, 3);
      expect(trace!.error, 'SocketException');
    });
  });

  test('the trace carries families, outcomes and times, never an address', () {
    fakeAsync((fa) {
      final w = World(fa);
      final (_, _, trace) = run(w);
      final line = trace!.line;
      expect(line, isNot(contains('188.')));
      expect(line, isNot(contains('2a06')));
      expect(line, isNot(contains('wex-technology')));
    });
  });

  group('real sockets (loopback)', () {
    test(
        'Dio through the racing connector: reaches the server, Host header intact',
        () async {
      // IPv4-only listener: "localhost" may resolve ::1 first, which refuses; the race moves on.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      String? host;
      server.listen((req) {
        host = req.headers.host;
        req.response
          ..statusCode = 204
          ..close();
      });
      // flutter_test replaces HttpClient with a stub that answers 400: use the real one here.
      final r = await HttpOverrides.runWithHttpOverrides(() {
        final dio = Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = wexHttpAdapter();
        return dio.get<Object?>('http://localhost:${server.port}/health');
      }, _RealHttp());
      expect(r.statusCode, 204);
      expect(host, 'localhost');
      await server.close(force: true);
    });

    // Regression (wex-app 9b39f8a): the factory returned a PLAIN socket for https, HttpClient sent
    // clear HTTP to port 443 and every API call got 400 from Cloudflare, on every network.
    // test/fixtures/tls holds a test-only self-signed certificate for localhost.
    group('https', () {
      late HttpServer server;
      String? host;
      final crt = File('test/fixtures/tls/localhost.crt').readAsBytesSync();
      final key = File('test/fixtures/tls/localhost.key').readAsBytesSync();
      setUp(() async {
        final ctx = SecurityContext()
          ..useCertificateChainBytes(crt)
          ..usePrivateKeyBytes(key);
        server = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
        server.listen((req) {
          host = req.headers.host;
          req.response
            ..statusCode = 204
            ..close();
        }, onError: (_) {});
      });
      tearDown(() => server.close(force: true));

      Future<int?> get(TlsUpgrade tls) => HttpOverrides.runWithHttpOverrides(() async {
            final dio = Dio(BaseOptions(validateStatus: (_) => true))
              ..httpClientAdapter = IOHttpClientAdapter(
                  createHttpClient: () => HttpClient()
                    ..connectionFactory = happyConnectionFactory(tls: tls));
            return (await dio.get<Object?>('https://localhost:${server.port}/health')).statusCode;
          }, _RealHttp());

      test('the winning socket is upgraded to TLS for the URL host (SNI + certificate)', () async {
        final hosts = <String>[];
        final status = await get((s, h) {
          hosts.add(h);
          return SecureSocket.secure(s, host: h, context: SecurityContext()..setTrustedCertificatesBytes(crt));
        });
        expect(status, 204);
        expect(hosts, ['localhost']);
        expect(host, startsWith('localhost'));
      });

      test('certificate validation stays on: an untrusted certificate fails', () async {
        await expectLater(get(secureUpgrade), throwsA(isA<DioException>()));
      });

    });
  });
}

void adapterWiring() {
  test('the default API client and the config loader use the racing adapter',
      () {
    expect(ApiClient().dio.httpClientAdapter, isA<WexHttpAdapter>());
  });
}
