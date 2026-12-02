import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import '../../app/env.dart';
import '../errors/failure.dart';
import '../utils/server_time.dart';
import 'api_envelope.dart';
import 'api_exception.dart';
import 'connectivity_service.dart' show NetEvent;
import 'request_meta.dart';
import 'snapshot_reader.dart';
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

  /// True while at least one request has been running for more than 6 s: "slow" banner.
  void Function(bool slow)? onSlow;

  /// A logical request ended (retries used up) on a 502/503/504: the API answered but is busy.
  void Function()? onServerBusy;

  /// A logical request ended on a timeout (connect, send or receive).
  void Function()? onTimeout;

  /// A stale answer was replaced in the background: screens may refresh from the cache.
  void Function()? onRevalidated;

  /// A saved copy fetched at this time is being shown because the network did not deliver.
  void Function(DateTime fetchedAt)? onStaleServed;

  /// The network delivered fresh catalogue data: any "last updated" note can go.
  void Function()? onFreshData;

  /// GET/HEAD are repeated after these pauses (3 retries, +-[jitter]). POST/PUT/PATCH/DELETE
  /// never, except a request carrying an `Idempotency-Key` header: at most [keyedRetries] repeats
  /// with the same key (the header travels with the options).
  final List<Duration> retryBackoff;
  final double jitter;
  final math.Random _random;
  static const slowAfter = Duration(seconds: 6);
  static const defaultBackoff = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 8),
  ];
  static const keyedRetries = 2;

  /// Longest `Retry-After` we honour (503/429).
  static const maxRetryAfter = Duration(seconds: 15);
  static const connectTimeout = Duration(seconds: 15);
  static const sendTimeout = Duration(seconds: 20);
  static const receiveTimeout = Duration(seconds: 30);

  /// Stale-while-revalidate answers for public catalogue GETs (home, products, product details).
  final SwrCache cache;

  /// Static fallback files for when the API fails with 5xx or a timeout.
  SnapshotReader? snapshots;

  ApiClient._(this.dio, this.serverTime, this.retryBackoff, this.cache,
      this.jitter, this._random);

  factory ApiClient({
    ServerTime? serverTime,
    Dio? dio,
    List<Duration>? retryBackoff,
    SwrCache? cache,
    double jitter = 0.2,
    math.Random? random,
    SnapshotReader? snapshots,
  }) {
    final st = serverTime ?? ServerTime();
    final d = dio ??
        Dio(BaseOptions(
          baseUrl: Env.apiBase,
          connectTimeout: connectTimeout,
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
          headers: {
            'Accept': 'application/json',
            'Accept-Language': 'ar',
            'X-Client': 'native',
          },
          // We handle non-2xx ourselves so the error contract surfaces.
          validateStatus: (_) => true,
        ));
    d.interceptors.add(const RequestMetaInterceptor());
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
    return ApiClient._(d, st, retryBackoff ?? defaultBackoff,
        cache ?? SwrCache(), jitter, random ?? math.Random())
      ..snapshots = snapshots;
  }

  Future<ApiEnvelope> request(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
    bool refresh = false,
    ProgressCallback? onSendProgress,
  }) async {
    var wasSlow = false;
    final slow = Timer(slowAfter, () {
      wasSlow = true;
      _slowActive++;
      onSlow?.call(true);
    });
    try {
      if (method == 'GET' && SwrCache.cacheable(path)) {
        return await _swrGet(path, query, options, refresh);
      }
      return await _send(method, path,
          query: query,
          body: body,
          options: options,
          onSendProgress: onSendProgress);
    } finally {
      slow.cancel();
      // The flag stays up while ANY request is still past 6 s; the last slow one to finish clears it.
      if (wasSlow) _slowActive--;
      if (_slowActive == 0) onSlow?.call(false);
    }
  }

  int _slowActive = 0;

  final _revalidating = <String>{};

  Future<ApiEnvelope> _swrGet(String path, Map<String, Object?>? query,
      Options? options, bool refresh) async {
    final key = cache.keyFor(path, query,
        authed: dio.options.headers.containsKey('Authorization'));
    final hit = refresh
        ? null
        : await cache.lookup(key); // pull-to-refresh asks the network
    if (hit != null && hit.fresh) return hit.value;
    if (hit != null) {
      // Stale: answer now, refresh behind the scenes.
      if (_revalidating.add(key)) {
        unawaited(
            _send('GET', path, query: query, options: options).then((env) {
          cache.write(key, env);
          onFreshData?.call();
          onRevalidated?.call();
        }).catchError((Object _) {
          onStaleServed?.call(hit.fetchedAt);
        }).whenComplete(() => _revalidating.remove(key)));
      }
      return hit.value;
    }
    try {
      final env = await _send('GET', path, query: query, options: options);
      cache.write(key, env);
      onFreshData?.call();
      return env;
    } on ApiException catch (e) {
      if (!_unavailable(e.failure) && !_serverDown(e.failure)) rethrow;
      // Nothing fresh could be had: an old saved copy beats an error screen.
      if (_serverDown(e.failure)) {
        final snap = await snapshots?.read(path, query);
        if (snap != null) {
          onStaleServed?.call(snap.generatedAt);
          return snap.envelope;
        }
      }
      final old = await cache.readOld(key);
      if (old == null) rethrow;
      onStaleServed?.call(old.fetchedAt);
      return old.value;
    }
  }

  /// 5xx or a timeout: the server (not the phone's network) is the problem.
  static bool _serverDown(Failure f) =>
      f is TimeoutFailure || (f is ServerFailure && (f.statusCode ?? 0) >= 500);

  /// The API could not serve (no answer, timeout, 502/503/504): worth falling back to saved data.
  static bool _unavailable(Failure f) =>
      f is NetworkFailure ||
      f is TimeoutFailure ||
      (f is ServerFailure && const {502, 503, 504}.contains(f.statusCode));

  /// Network layer: one logical request, with the retry policy.
  Future<ApiEnvelope> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
    ProgressCallback? onSendProgress,
  }) async {
    final safe = method == 'GET' || method == 'HEAD';
    final keyed = options?.headers?.keys
            .any((k) => k.toLowerCase() == 'idempotency-key') ??
        false;
    final maxRetries = safe
        ? retryBackoff.length
        : keyed
            ? math.min(keyedRetries, retryBackoff.length)
            : 0;
    var attempt = 0;
    while (true) {
      try {
        return await _sendOnce(method, path,
            query: query,
            // A multipart body is single-use: every attempt gets its own copy.
            body: body is FormData ? body.clone() : body,
            options: options,
            onSendProgress: onSendProgress);
      } on ApiException catch (e) {
        final f = e.failure;
        final transient = f is NetworkFailure ||
            f is TimeoutFailure ||
            f is RateLimitedFailure ||
            (f is ServerFailure &&
                const {502, 503, 504}.contains(f.statusCode));
        final asked = switch (f) {
          ServerFailure(:final retryAfter) => retryAfter,
          RateLimitedFailure(:final retryAfter) => retryAfter,
          _ => null,
        };
        // A server that asks for more than 15 s is told "no": the caller shows the wait.
        final tooLong = asked != null && asked > maxRetryAfter;
        if (!transient || tooLong || attempt >= maxRetries) {
          // Reported once per logical request, not once per attempt.
          if (f is NetworkFailure) {
            onReachability?.call(false);
          } else if (f is TimeoutFailure) {
            onTimeout?.call();
          } else if (f is ServerFailure &&
              const {502, 503, 504}.contains(f.statusCode)) {
            onServerBusy?.call();
          }
          rethrow;
        }
        await Future<void>.delayed(_pause(f, attempt));
        attempt++;
      }
    }
  }

  Duration _pause(Failure f, int attempt) {
    final asked = switch (f) {
      ServerFailure(:final retryAfter) => retryAfter,
      RateLimitedFailure(:final retryAfter) => retryAfter,
      _ => null,
    };
    if (asked != null) return asked;
    final base = retryBackoff[attempt].inMilliseconds;
    final factor = 1 + jitter * (2 * _random.nextDouble() - 1);
    return Duration(milliseconds: (base * factor).round());
  }

  Future<ApiEnvelope> _sendOnce(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    Options? options,
    ProgressCallback? onSendProgress,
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
          onSendProgress: onSendProgress,
          options: (options ?? Options()).copyWith(method: method),
        );
      } on DioException catch (e) {
        final answered = e.response;
        if (answered != null) {
          // The host answered (e.g. a body Dio could not decode): reachable, but the call failed.
          // It is an API error, never a "no internet" failure.
          if (!_gateway(answered.statusCode ?? 0)) onReachability?.call(true);
          onNetEvent?.call(NetEvent(NetEvent.sanitizePath(path),
              status: answered.statusCode));
          throw ApiException(failureFromResponse(
              answered.statusCode ?? 0, answered.data,
              headerRequestId: answered.headers.value('x-request-id'),
              sentRequestId: sentRequestId(e.requestOptions),
              retryAfterHeader: answered.headers.value('retry-after')));
        } else {
          onNetEvent?.call(NetEvent(NetEvent.sanitizePath(path),
              error: NetEvent.errorType(e)));
        }
        throw ApiException(failureFromDio(e));
      }
      final status = resp.statusCode ?? 0;
      // 502/503/504: something answered, but the API is not serving. The end of the request
      // reports "server busy"; it must not flash "online" between attempts.
      if (!_gateway(status)) onReachability?.call(true);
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
          sentRequestId: sentRequestId(resp.requestOptions),
          retryAfterHeader: resp.headers.value('retry-after'),
        ));
      }
      final env = ApiEnvelope.fromJson(Map<String, dynamic>.from(raw));
      if (!env.success) {
        throw ApiException(failureFromResponse(
          status,
          raw,
          headerRequestId: resp.headers.value('x-request-id'),
          sentRequestId: sentRequestId(resp.requestOptions),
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
  Future<ApiEnvelope> post(String path,
          {Object? body, Options? options, ProgressCallback? onSendProgress}) =>
      request('POST', path,
          body: body, options: options, onSendProgress: onSendProgress);
  Future<ApiEnvelope> patch(String path, {Object? body}) =>
      request('PATCH', path, body: body);
  Future<ApiEnvelope> delete(String path, {Object? body}) =>
      request('DELETE', path, body: body);
}

bool _gateway(int status) => status == 502 || status == 503 || status == 504;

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
