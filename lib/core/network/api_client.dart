import 'dart:async';

import 'package:dio/dio.dart';
import '../../app/env.dart';
import '../errors/failure.dart';
import '../utils/server_time.dart';
import 'api_envelope.dart';
import 'api_exception.dart';
import 'connectivity_service.dart' show NetEvent;
import 'swr_cache.dart';

/// Called when a request got 401 on an authenticated call: refresh the session.
/// Returns true when a new access token is in place and the call may be repeated.
typedef SessionRefresher = Future<bool> Function();

/// Thin wrapper over Dio that unwraps the Wex API envelope, maps every failure to a typed
/// [Failure] (thrown inside [ApiException]) and tracks server time.
///
/// Native client contract: never sends an Origin header (Dio does not add one) and always
/// sends `X-Client: native`, so /auth/* returns the refresh token in the JSON body.
class ApiClient {
  final Dio dio;
  final ServerTime serverTime;

  /// Set by the auth layer.
  SessionRefresher? refreshSession;

  /// Set by the reachability layer: true after any HTTP response, false on transport failure.
  void Function(bool online)? onReachability;

  /// Every request outcome: path (no query) + HTTP status, or the exception type when nothing
  /// answered. Feeds the closed-testing diagnostics line; carries no tokens, bodies or queries.
  void Function(NetEvent event)? onNetEvent;

  /// A request crossed 6 s (true) or a later one finished under it (false): "slow" banner.
  void Function(bool slow)? onSlow;

  /// A stale answer was replaced in the background: screens may refresh from the cache.
  void Function()? onRevalidated;

  /// Idempotent GETs are repeated after these pauses (2 retries). POST/PUT/PATCH/DELETE never.
  final List<Duration> retryBackoff;
  static const slowAfter = Duration(seconds: 6);

  /// Stale-while-revalidate answers for public catalogue GETs (home, products, product details).
  final SwrCache cache;

  ApiClient._(this.dio, this.serverTime, this.retryBackoff, this.cache);

  factory ApiClient({
    ServerTime? serverTime,
    Dio? dio,
    List<Duration>? retryBackoff,
    SwrCache? cache,
  }) {
    final st = serverTime ?? ServerTime();
    final d = dio ??
        Dio(BaseOptions(
          baseUrl: Env.apiBase,
          connectTimeout: const Duration(seconds: 6),
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          headers: {
            'Accept': 'application/json',
            'Accept-Language': 'ar',
            'X-Client': 'native',
          },
          // We handle non-2xx ourselves so the error contract surfaces.
          validateStatus: (_) => true,
        ));
    d.interceptors.add(InterceptorsWrapper(
      onResponse: (resp, handler) {
        final dateHeader = resp.headers.value('date');
        if (dateHeader != null) {
          final parsed = _parseHttpDate(dateHeader);
          if (parsed != null) st.sync(parsed);
        }
        handler.next(resp);
      },
    ));
    return ApiClient._(
        d,
        st,
        retryBackoff ??
            const [Duration(milliseconds: 400), Duration(milliseconds: 1200)],
        cache ?? SwrCache());
  }

  Future<ApiEnvelope> request(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
    bool refresh = false,
  }) async {
    var wasSlow = false;
    final slow = Timer(slowAfter, () {
      wasSlow = true;
      onSlow?.call(true);
    });
    try {
      if (method == 'GET' && SwrCache.cacheable(path)) {
        return await _swrGet(path, query, options, refresh);
      }
      return await _send(method, path,
          query: query, body: body, options: options);
    } finally {
      slow.cancel();
      if (!wasSlow) onSlow?.call(false);
    }
  }

  final _revalidating = <String>{};

  Future<ApiEnvelope> _swrGet(String path, Map<String, Object?>? query,
      Options? options, bool refresh) async {
    final key = cache.keyFor(path, query,
        authed: dio.options.headers.containsKey('Authorization'));
    final hit =
        refresh ? null : cache.read(key); // pull-to-refresh asks the network
    if (hit != null && hit.fresh) return hit.value;
    if (hit != null) {
      // Stale: answer now, refresh behind the scenes.
      if (_revalidating.add(key)) {
        unawaited(_send('GET', path, query: query, options: options)
            .then((env) {
              cache.write(key, env);
              onRevalidated?.call();
            })
            .catchError((Object _) {})
            .whenComplete(() => _revalidating.remove(key)));
      }
      return hit.value;
    }
    final env = await _send('GET', path, query: query, options: options);
    cache.write(key, env);
    return env;
  }

  /// Network layer: one logical request, with the GET retry policy.
  Future<ApiEnvelope> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
  }) async {
    final idempotent = method == 'GET' || method == 'HEAD';
    var attempt = 0;
    while (true) {
      try {
        return await _sendOnce(method, path,
            query: query, body: body, options: options);
      } on ApiException catch (e) {
        final f = e.failure;
        final transient = f is NetworkFailure ||
            f is TimeoutFailure ||
            (f is ServerFailure &&
                const {502, 503, 504}.contains(f.statusCode));
        if (!idempotent || !transient || attempt >= retryBackoff.length) {
          // Reported once per logical request, not once per attempt.
          if (f is NetworkFailure || f is TimeoutFailure) {
            onReachability?.call(false);
          }
          rethrow;
        }
        await Future<void>.delayed(retryBackoff[attempt]);
        attempt++;
      }
    }
  }

  Future<ApiEnvelope> _sendOnce(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
  }) async {
    final isAuthCall = path.startsWith('/auth/');
    var retried = false;
    while (true) {
      final Response<Object?> resp;
      try {
        resp = await dio.request<Object?>(
          path,
          queryParameters: query,
          data: body,
          options: (options ?? Options()).copyWith(method: method),
        );
      } on DioException catch (e) {
        final answered = e.response;
        if (answered != null) {
          // The host answered (e.g. a body Dio could not decode): reachable, but the call failed.
          // It is an API error, never a "no internet" failure.
          onReachability?.call(true);
          onNetEvent?.call(NetEvent(NetEvent.sanitizePath(path),
              status: answered.statusCode));
          throw ApiException(failureFromResponse(
              answered.statusCode ?? 0, answered.data,
              headerRequestId: answered.headers.value('x-request-id')));
        } else {
          onNetEvent?.call(NetEvent(NetEvent.sanitizePath(path),
              error: NetEvent.errorType(e)));
        }
        throw ApiException(failureFromDio(e));
      }
      onReachability?.call(true);
      final status = resp.statusCode ?? 0;
      onNetEvent?.call(NetEvent(NetEvent.sanitizePath(path), status: status));
      final raw = resp.data;
      if (status == 401 &&
          !isAuthCall &&
          !retried &&
          dio.options.headers.containsKey('Authorization')) {
        retried = true;
        final ok = await (refreshSession?.call() ?? Future.value(false));
        if (ok) continue;
      }
      if (status == 304) return ApiEnvelope.notModified();
      final isJson = raw is Map;
      if (status < 200 || status >= 300 || !isJson) {
        throw ApiException(failureFromResponse(
          status,
          raw,
          headerRequestId: resp.headers.value('x-request-id'),
          retryAfterHeader: resp.headers.value('retry-after'),
        ));
      }
      final env = ApiEnvelope.fromJson(Map<String, dynamic>.from(raw));
      if (!env.success) {
        throw ApiException(failureFromResponse(
          status,
          raw,
          headerRequestId: resp.headers.value('x-request-id'),
        ));
      }
      return env;
    }
  }

  /// [refresh]: skip the stale-while-revalidate copy and ask the network (pull-to-refresh).
  Future<ApiEnvelope> get(String path,
          {Map<String, Object?>? query,
          bool refresh = false,
          Options? options}) =>
      request('GET', path, query: query, refresh: refresh, options: options);
  Future<ApiEnvelope> post(String path, {Object? body, Options? options}) =>
      request('POST', path, body: body, options: options);
  Future<ApiEnvelope> patch(String path, {Object? body}) =>
      request('PATCH', path, body: body);
  Future<ApiEnvelope> delete(String path, {Object? body}) =>
      request('DELETE', path, body: body);
}

DateTime? _parseHttpDate(String value) {
  try {
    return HttpDateParser.parse(value);
  } catch (_) {
    return null;
  }
}

/// Minimal RFC-1123 HTTP date parser (avoids extra deps).
abstract final class HttpDateParser {
  static const _months = {
    'Jan': 1,
    'Feb': 2,
    'Mar': 3,
    'Apr': 4,
    'May': 5,
    'Jun': 6,
    'Jul': 7,
    'Aug': 8,
    'Sep': 9,
    'Oct': 10,
    'Nov': 11,
    'Dec': 12,
  };

  static DateTime? parse(String s) {
    // e.g. "Wed, 26 Nov 2026 20:00:00 GMT"
    final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2})')
        .firstMatch(s);
    if (m == null) return null;
    final month = _months[m.group(2)];
    if (month == null) return null;
    return DateTime.utc(
      int.parse(m.group(3)!),
      month,
      int.parse(m.group(1)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    );
  }
}
