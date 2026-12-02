import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/connectivity_service.dart';
import 'package:wex_app/core/network/swr_cache.dart';

import 'support/harness.dart';

ApiClient _client(ScriptedAdapter a) => ApiClient(
      dio: Dio(BaseOptions(
          baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
        ..httpClientAdapter = a,
      retryBackoff: const [],
      cache: SwrCache(),
    );

Future<void> _swallow(Future<Object?> f) async {
  try {
    await f;
  } on ApiException {
    // expected
  }
}

void main() {
  group('ApiClient reachability: any HTTP response is online', () {
    for (final s in [400, 401, 403, 404, 422, 429, 500]) {
      test('$s reports a response, never a transport failure', () async {
        final seen = <bool>[];
        final c = _client(ScriptedAdapter((o, n) async =>
            ScriptedAdapter.json(s, {'success': false, 'message': 'x'})))
          ..onReachability = seen.add;
        await _swallow(c.get('/orders'));
        expect(seen, [true]);
      });
    }

    test('an HTML (non-JSON) 200 is still a response from the host', () async {
      final seen = <bool>[];
      final c = _client(ScriptedAdapter(
          (o, n) async => ResponseBody.fromString('<html>', 200)))
        ..onReachability = seen.add;
      await _swallow(c.get('/products'));
      expect(seen, [true]);
    });

    test('an undecodable JSON body (a DioException WITH a response) is online',
        () async {
      final seen = <bool>[];
      final c = _client(ScriptedAdapter((o, n) async => throw DioException(
            requestOptions: o,
            type: DioExceptionType.unknown,
            error: const FormatException('bad json'),
            response: Response(requestOptions: o, statusCode: 200),
          )))
        ..onReachability = seen.add;
      await _swallow(c.get('/products'));
      expect(seen, [true]);
    });

    for (final t in [
      DioExceptionType.connectionError,
      DioExceptionType.badCertificate,
    ]) {
      test('${t.name} with no response is a transport failure', () async {
        final seen = <bool>[];
        final c = _client(ScriptedAdapter((o, n) async =>
            throw DioException(requestOptions: o, type: t, error: Object())))
          ..onReachability = seen.add;
        await _swallow(c.get('/orders'));
        expect(seen, [false]);
      });
    }

    for (final t in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      test('${t.name} is reported as a timeout, not as "offline"', () async {
        final seen = <bool>[];
        var timeouts = 0;
        final c = _client(ScriptedAdapter((o, n) async =>
            throw DioException(requestOptions: o, type: t, error: Object())))
          ..onReachability = seen.add
          ..onTimeout = () => timeouts++;
        await _swallow(c.get('/orders'));
        expect(seen, isEmpty);
        expect(timeouts, 1);
      });
    }

    test('a successful request flips the service to online at once', () async {
      final svc = ConnectivityService(() async => false,
          hasNetwork: () async => true, observe: false);
      addTearDown(svc.dispose);
      await svc.check();
      expect(svc.state.status, NetStatus.limited);
      final c = _client(ScriptedAdapter((o, n) async => ScriptedAdapter.json(
          200, {'success': true, 'message': '', 'data': 1})))
        ..onReachability = (ok) => ok ? svc.reportResponse() : null;
      await c.get('/products');
      expect(svc.state.status, NetStatus.online);
    });

    test('a 500 flips limited to online too (error state, never the banner)',
        () async {
      final svc = ConnectivityService(() async => false,
          hasNetwork: () async => true, observe: false);
      addTearDown(svc.dispose);
      await svc.check();
      final c = _client(ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(500, {'success': false})))
        ..onReachability = (ok) => ok ? svc.reportResponse() : null;
      await _swallow(c.get('/products'));
      expect(svc.state.status, NetStatus.online);
    });
  });

  group('ApiClient net events', () {
    test('path and status, no query', () async {
      final seen = <NetEvent>[];
      final c = _client(ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(401, {'success': false})))
        ..onNetEvent = seen.add;
      await _swallow(c.get('/notifications', query: {'email': 'a@b.c'}));
      expect(seen.single, const NetEvent('/notifications', status: 401));
      expect(seen.single.line, isNot(contains('a@b.c')));
    });

    test('transport failure carries the exception type', () async {
      final seen = <NetEvent>[];
      final c = _client(ScriptedAdapter((o, n) async => throw DioException(
          requestOptions: o, type: DioExceptionType.connectionError)))
        ..onNetEvent = seen.add;
      await _swallow(c.get('/orders'));
      expect(seen.single.path, '/orders');
      expect(seen.single.error, 'connectionError');
    });
  });
}
