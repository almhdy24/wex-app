import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/connectivity_service.dart';

import 'support/harness.dart';

Dio _dio(ScriptedAdapter a) => Dio(BaseOptions(
      baseUrl: 'https://example.test/api/v1',
      validateStatus: (_) => true,
    ))
      ..httpClientAdapter = a;

ResponseBody _status(int s) => ResponseBody.fromString('', s);

ApiProbe _probe(ScriptedAdapter a,
        {Duration budget = const Duration(seconds: 2),
        void Function(NetEvent)? onEvent}) =>
    apiHealthProbe('https://example.test/api/v1',
        dio: _dio(a), budget: budget, onEvent: onEvent);

void main() {
  test(
      'the probe budget is 8 s (slow mobile connect + TLS must not false-flag)',
      () {
    expect(ConnectivityService.probeTimeout, const Duration(seconds: 8));
  });

  test('204 from /health: reachable, one request', () async {
    final a = ScriptedAdapter((o, n) async => _status(204));
    expect(await _probe(a)(), isTrue);
    expect(a.requests.map((r) => r.path), ['/health']);
  });

  test('404 on /health falls back to /app-config; a 200 there is reachable',
      () async {
    final a = ScriptedAdapter(
        (o, n) async => _status(o.path == '/health' ? 404 : 200));
    expect(await _probe(a)(), isTrue);
    expect(a.requests.map((r) => r.path), ['/health', '/app-config']);
  });

  test('405 on /health also falls back', () async {
    final a = ScriptedAdapter(
        (o, n) async => _status(o.path == '/health' ? 405 : 200));
    expect(await _probe(a)(), isTrue);
    expect(a.requests.length, 2);
  });

  test('404 on both is still reachable: the server answered', () async {
    final a = ScriptedAdapter((o, n) async => _status(404));
    expect(await _probe(a)(), isTrue);
  });

  for (final s in [401, 403, 429, 500, 502, 503]) {
    test('$s from /health is reachable (any HTTP answer proves the network)',
        () async {
      final a = ScriptedAdapter((o, n) async => _status(s));
      expect(await _probe(a)(), isTrue);
      expect(a.requests.length, 1, reason: 'no fallback for $s');
    });
  }

  DioException err(RequestOptions o, DioExceptionType t, [Object? inner]) =>
      DioException(requestOptions: o, type: t, error: inner);

  test('DNS failure: limited', () async {
    final a = ScriptedAdapter((o, n) async => throw err(
        o,
        DioExceptionType.connectionError,
        const SocketException('Failed host lookup')));
    expect(await _probe(a)(), isFalse);
  });

  test('connection refused: limited', () async {
    final a = ScriptedAdapter((o, n) async => throw err(
        o, DioExceptionType.connectionError, const SocketException('refused')));
    expect(await _probe(a)(), isFalse);
  });

  test('TLS failure: limited', () async {
    final a = ScriptedAdapter((o, n) async => throw err(
        o, DioExceptionType.badCertificate, const HandshakeException('tls')));
    expect(await _probe(a)(), isFalse);
  });

  test('Dio connect timeout: limited', () async {
    final a = ScriptedAdapter(
        (o, n) async => throw err(o, DioExceptionType.connectionTimeout));
    expect(await _probe(a)(), isFalse);
  });

  test('a hanging server is cut at the budget (whole probe, both requests)',
      () async {
    final a = ScriptedAdapter((o, n) => Completer<ResponseBody>().future);
    final sw = Stopwatch()..start();
    expect(
        await _probe(a, budget: const Duration(milliseconds: 150))(), isFalse);
    expect(sw.elapsedMilliseconds, lessThan(1500));
  });

  test('events carry path and status, or the exception type, never a query',
      () async {
    final seen = <NetEvent>[];
    final a = ScriptedAdapter((o, n) async => _status(500));
    await _probe(a, onEvent: seen.add)();
    expect(seen.single.path, '/health');
    expect(seen.single.status, 500);
    final b = ScriptedAdapter((o, n) async => throw err(
        o, DioExceptionType.connectionError, const SocketException('x')));
    seen.clear();
    await _probe(b, onEvent: seen.add)();
    expect(seen.single.status, isNull);
    expect(seen.single.error, contains('connectionError'));
    expect(seen.single.error, contains('SocketException'));
  });

  group('NetEvent.sanitizePath', () {
    test('drops query and fragment', () {
      expect(
          NetEvent.sanitizePath('/orders?token=abc&email=a@b.c#x'), '/orders');
    });
    test('masks emails and long opaque segments', () {
      expect(NetEvent.sanitizePath('/auth/a@b.com/x'), '/auth/:x/x');
      expect(NetEvent.sanitizePath('/r/${'a' * 40}'), '/r/:x');
    });
    test('keeps ordinary paths', () {
      expect(NetEvent.sanitizePath('/products/hp-probook-440'),
          '/products/hp-probook-440');
    });
  });
}
