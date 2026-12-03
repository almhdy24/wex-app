import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/net_config.dart';
import 'package:wex_app/core/network/net_probe.dart';

import 'support/harness.dart';

ResponseBody _s(int s) => ResponseBody.fromString('', s);

Dio _dio(ScriptedAdapter a) =>
    Dio(BaseOptions(validateStatus: (_) => true))..httpClientAdapter = a;

const _cfg = NetConfig(probeTimeout: Duration(milliseconds: 300));

void main() {
  group('independent probe', () {
    test('asks every probe URL at once, with none of our headers', () async {
      final a = ScriptedAdapter((o, n) async => _s(204));
      final r = await independentProbe(dio: _dio(a))(_cfg);
      expect(r.ok, isTrue);
      expect(a.requests.map((o) => o.uri.toString()).toSet(),
          NetConfig.defaultProbes.toSet());
      for (final o in a.requests) {
        final keys = o.headers.keys.map((k) => k.toLowerCase()).toSet();
        expect(keys.intersection({'authorization', 'x-client', 'x-request-id'}),
            isEmpty);
      }
    });

    test('the real client has no interceptors of ours, no default headers', () {
      final d = bareDio(timeout: const Duration(seconds: 4));
      expect(d.options.headers, isEmpty);
      expect(d.interceptors.map((i) => i.runtimeType.toString()),
          isNot(contains('RequestMetaInterceptor')));
    });

    test('first success wins even when the other URL hangs', () async {
      final hang = Completer<ResponseBody>();
      final a = ScriptedAdapter((o, n) =>
          o.uri.host.contains('gstatic') ? Future.value(_s(204)) : hang.future);
      final r = await independentProbe(dio: _dio(a))(_cfg);
      expect(r.ok, isTrue);
    });

    test('a failing URL does not hide a working one', () async {
      final a = ScriptedAdapter((o, n) => o.uri.host.contains('gstatic')
          ? Future.error(
              DioException(requestOptions: o, type: DioExceptionType.unknown))
          : Future.value(_s(200)));
      expect((await independentProbe(dio: _dio(a))(_cfg)).ok, isTrue);
    });

    test('a non-2xx answer is not a success; all failing = failed', () async {
      final a = ScriptedAdapter((o, n) async => _s(503));
      expect((await independentProbe(dio: _dio(a))(_cfg)).ok, isFalse);
    });

    test('hanging URLs are cut at the probe timeout', () async {
      final a = ScriptedAdapter((o, n) => Completer<ResponseBody>().future);
      final r = await independentProbe(dio: _dio(a))(_cfg);
      expect(r.ok, isFalse);
    });

    test('the probe list comes from the config', () async {
      final a = ScriptedAdapter((o, n) async => _s(204));
      await independentProbe(dio: _dio(a))(NetConfig.fromJson({
        'probes': ['https://one.example/p']
      }));
      expect(a.requests.single.uri.toString(), 'https://one.example/p');
    });

    test('RTT is measured with the injected clock', () async {
      var t = DateTime(2026);
      final a = ScriptedAdapter((o, n) async {
        t = t.add(const Duration(milliseconds: 700));
        return _s(204);
      });
      final r = await independentProbe(dio: _dio(a), now: () => t)(
          NetConfig.fromJson({
        'probes': ['https://one.example/p'],
        'probe_timeout_ms': 300
      }));
      expect(r.rtt, const Duration(milliseconds: 700));
    });
  });

  group('health probe', () {
    test('204 is healthy; GET /health with no credentials', () async {
      final a = ScriptedAdapter((o, n) async => _s(204));
      final r = await healthProbe(dio: _dio(a))(_cfg);
      expect(r.ok, isTrue);
      expect(a.requests.single.method, 'GET');
      expect(a.requests.single.path, '/health');
      expect(a.requests.single.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')));
    });

    for (final s in [200, 301, 401, 404, 500, 502, 503, 504]) {
      test('$s is not healthy: only 204 is', () async {
        final a = ScriptedAdapter((o, n) async => _s(s));
        expect((await healthProbe(dio: _dio(a))(_cfg)).ok, isFalse);
      });
    }

    test('an error or a hang is a failure', () async {
      final a = ScriptedAdapter((o, n) => Future.error(DioException(
          requestOptions: o, type: DioExceptionType.connectionError)));
      expect((await healthProbe(dio: _dio(a))(_cfg)).ok, isFalse);
      final h = ScriptedAdapter((o, n) => Completer<ResponseBody>().future);
      expect(
          (await healthProbe(dio: _dio(h))(
                  const NetConfig(healthTimeout: Duration(milliseconds: 200))))
              .ok,
          isFalse);
    });
  });
}
