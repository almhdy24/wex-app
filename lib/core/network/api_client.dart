import 'package:dio/dio.dart';
import '../../app/env.dart';
import '../errors/failure.dart';
import '../utils/server_time.dart';
import 'api_envelope.dart';
import 'api_exception.dart';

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

  ApiClient._(this.dio, this.serverTime);

  factory ApiClient({ServerTime? serverTime, Dio? dio}) {
    final st = serverTime ?? ServerTime();
    final d = dio ??
        Dio(BaseOptions(
          baseUrl: Env.apiBase,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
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
    return ApiClient._(d, st);
  }

  Future<ApiEnvelope> request(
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
        final f = failureFromDio(e);
        if (f is NetworkFailure || f is TimeoutFailure) {
          onReachability?.call(false);
        }
        throw ApiException(f);
      }
      onReachability?.call(true);
      final status = resp.statusCode ?? 0;
      final raw = resp.data;
      if (status == 401 &&
          !isAuthCall &&
          !retried &&
          dio.options.headers.containsKey('Authorization')) {
        retried = true;
        final ok = await (refreshSession?.call() ?? Future.value(false));
        if (ok) continue;
      }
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

  Future<ApiEnvelope> get(String path, {Map<String, Object?>? query}) =>
      request('GET', path, query: query);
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
