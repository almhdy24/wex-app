import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';

import 'support/harness.dart';

ApiClient _client(ScriptedAdapter a) {
  final dio = Dio(BaseOptions(
    baseUrl: 'https://example.test/api/v1',
    headers: {
      'Accept': 'application/json',
      'Accept-Language': 'ar',
      'X-Client': 'native',
    },
    validateStatus: (_) => true,
  ))
    ..httpClientAdapter = a;
  return ApiClient(dio: dio);
}

void main() {
  test('native contract: X-Client native and NO Origin header', () async {
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(
        200, {'success': true, 'message': '', 'data': {}}));
    await _client(a).post('/auth/email/request', body: {'email': 'a@b.co'});
    final h = a.requests.single.headers;
    expect(h['X-Client'], 'native');
    expect(h.keys.map((k) => k.toLowerCase()), isNot(contains('origin')));
  });

  test('error responses become typed failures with the request id', () async {
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(422, {
          'success': false,
          'message': 'x',
          'error': {
            'code': 'VALIDATION_FAILED',
            'message': 'x',
            'fields': {
              'email': ['بريد غير صحيح']
            },
            'request_id': 'r-9'
          }
        }, headers: {
          'x-request-id': ['r-9']
        }));
    try {
      await _client(a).post('/auth/email/request', body: {});
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.failure, isA<ValidationFailure>());
      expect(e.fieldError('email'), 'بريد غير صحيح');
      // Ours wins over a different server id (the server row is keyed by the id we sent).
      expect(e.failure.requestId, a.requests.single.headers['X-Request-Id']);
    }
  });

  test('429 carries Retry-After', () async {
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(429, {
          'success': false,
          'error': {'code': 'RATE_LIMITED', 'message': 'x', 'fields': {}}
        }, headers: {
          'retry-after': ['17']
        }));
    final f = await _client(a)
        .get('/x')
        .then<Failure?>((_) => null)
        .catchError((Object e) => failureOf(e));
    expect(f, isA<RateLimitedFailure>());
    expect((f! as RateLimitedFailure).retryAfter, const Duration(seconds: 17));
  });

  test('transport failure becomes NetworkFailure and is reported once',
      () async {
    var seen = 0;
    final a = ScriptedAdapter((o, n) async => throw DioException(
        requestOptions: o, type: DioExceptionType.connectionError));
    final c = _client(a)..onRequestFailed = () => seen++;
    await expectLater(
        c.get('/x'),
        throwsA(isA<ApiException>()
            .having((e) => e.failure, 'failure', isA<NetworkFailure>())));
    expect(seen, 1);

    final ok = ScriptedAdapter((o, n) async => ScriptedAdapter.json(
        200, {'success': true, 'message': '', 'data': []}));
    final c2 = _client(ok)..onRequestFailed = () => seen++;
    await c2.get('/x');
    expect(seen, 1, reason: 'a success reports no failure');
  });

  test('401 on an authed call refreshes once and replays the request',
      () async {
    var refreshes = 0;
    final a = ScriptedAdapter((o, n) async {
      if (n == 1) {
        return ScriptedAdapter.json(401, {
          'success': false,
          'error': {'code': 'UNAUTHORIZED', 'message': 'x', 'fields': {}}
        });
      }
      return ScriptedAdapter.json(200, {
        'success': true,
        'message': '',
        'data': {'ok': true}
      });
    });
    final c = _client(a);
    c.dio.options.headers['Authorization'] = 'Bearer old';
    c.refreshSession = () async {
      refreshes++;
      c.dio.options.headers['Authorization'] = 'Bearer new';
      return true;
    };
    final env = await c.get('/me');
    expect(refreshes, 1);
    expect(a.requests, hasLength(2));
    expect(a.requests.last.headers['Authorization'], 'Bearer new');
    expect(env.data, {'ok': true});
  });

  test('refresh failure surfaces Unauthorized (no endless loop)', () async {
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(401, {
          'success': false,
          'error': {'code': 'UNAUTHORIZED', 'message': 'x', 'fields': {}}
        }));
    final c = _client(a);
    c.dio.options.headers['Authorization'] = 'Bearer old';
    c.refreshSession = () async => false;
    await expectLater(
        c.get('/me'),
        throwsA(isA<ApiException>()
            .having((e) => e.failure, 'failure', isA<UnauthorizedFailure>())));
    expect(a.requests, hasLength(1));
  });

  test('guests (no token) never trigger a refresh', () async {
    var refreshes = 0;
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(401, {
          'success': false,
          'error': {'code': 'UNAUTHORIZED', 'message': 'x', 'fields': {}}
        }));
    final c = _client(a)..refreshSession = () async => ++refreshes > 0;
    await expectLater(c.get('/notifications'), throwsA(isA<ApiException>()));
    expect(refreshes, 0);
  });

  test('/auth/* 401 never refreshes (wrong code is not an expired session)',
      () async {
    var refreshes = 0;
    final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(401, {
          'success': false,
          'error': {'code': 'UNAUTHORIZED', 'message': 'x', 'fields': {}}
        }));
    final c = _client(a);
    c.dio.options.headers['Authorization'] = 'Bearer old';
    c.refreshSession = () async => ++refreshes > 0;
    await expectLater(
        c.post('/auth/refresh', body: {}), throwsA(isA<ApiException>()));
    expect(refreshes, 0);
  });
}
