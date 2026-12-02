import 'package:dio/dio.dart';
import '../network/request_meta.dart';
import '../strings.dart';
import '../utils/formatters.dart';

/// Typed result of any failed API call. Built from the v1 error contract
/// `{error:{code,message,fields,request_id}}` (legacy `{message,errors}` still understood).
sealed class Failure {
  /// Arabic, user-presentable text (server copy when it sent one, glossary copy otherwise).
  /// Empty when the caller wants the glossary default ([defaultMessage], from the shared err.* copy).
  final String _message;
  String get message => _message.isEmpty ? defaultMessage : _message;

  /// Glossary copy for this kind of failure (shared err.* strings).
  String get defaultMessage => Ar.unexpectedError;
  final int? statusCode;
  final String? requestId;
  const Failure(String message, {this.statusCode, this.requestId})
      : _message = message;

  /// First message of a field error, or null.
  String? fieldError(String field) => null;

  /// Field -> first message, for inline display.
  Map<String, String> get fieldErrors => const {};

  /// True when trying the same request again can reasonably succeed.
  bool get retryable => false;

  /// Reference to show (and let the user copy) when the failure is not self-explanatory.
  String? get reference => null;

  @override
  String toString() => '$runtimeType($statusCode): $message';
}

final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = '', String? requestId])
      : super(requestId: requestId);
  @override
  String get defaultMessage => Ar.failNetwork;
  @override
  bool get retryable => true;
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure([super.message = '', String? requestId])
      : super(requestId: requestId);
  @override
  String get defaultMessage => Ar.failTimeout;
  @override
  bool get retryable => true;
}

final class ValidationFailure extends Failure {
  final Map<String, List<String>> fields;
  const ValidationFailure(super.message,
      {this.fields = const {}, super.statusCode, super.requestId});
  @override
  String? fieldError(String field) {
    final l = fields[field];
    return (l == null || l.isEmpty) ? null : l.first;
  }

  @override
  Map<String, String> get fieldErrors => {
        for (final e in fields.entries)
          if (e.value.isNotEmpty) e.key: e.value.first
      };
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure(super.message, {super.statusCode, super.requestId});
}

final class AccountInactiveFailure extends Failure {
  const AccountInactiveFailure(super.message,
      {super.statusCode, super.requestId});
}

final class ForbiddenFailure extends Failure {
  const ForbiddenFailure(super.message, {super.statusCode, super.requestId});
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message, {super.statusCode, super.requestId});
}

final class ConflictFailure extends Failure {
  const ConflictFailure(super.message, {super.statusCode, super.requestId});
}

final class IdempotencyKeyReusedFailure extends Failure {
  const IdempotencyKeyReusedFailure(super.message,
      {super.statusCode, super.requestId});
}

final class RateLimitedFailure extends Failure {
  final Duration? retryAfter;
  const RateLimitedFailure(super.message,
      {this.retryAfter, super.statusCode, super.requestId});
  @override
  bool get retryable => true;
}

final class MailUnavailableFailure extends Failure {
  const MailUnavailableFailure(super.message,
      {super.statusCode, super.requestId});
  @override
  bool get retryable => true;
}

final class ServerFailure extends Failure {
  /// `Retry-After` (seconds) the server sent with a 503/5xx; null when absent.
  final Duration? retryAfter;
  const ServerFailure(super.message,
      {this.retryAfter, super.statusCode, super.requestId});
  @override
  bool get retryable => true;
  @override
  String? get reference => requestId;
}

/// Anything we cannot classify. The only place the generic copy is allowed; always carries a
/// reference id so support can find it.
final class UnknownFailure extends Failure {
  final String ref;
  const UnknownFailure(this.ref, {super.statusCode}) : super('');
  @override
  bool get retryable => true;
  @override
  String? get reference => ref;
}

/// Local reference for failures without a server request id (time based, short).
String newReference() => newRequestId();

/// Builds a [Failure] from an HTTP status, decoded JSON body and headers.
Failure failureFromResponse(
  int? status,
  Object? body, {
  String? headerRequestId,
  String? retryAfterHeader,
  String? sentRequestId,
}) {
  final map = body is Map ? Map<String, Object?>.from(body) : const {};
  final err = map['error'] is Map
      ? Map<String, Object?>.from(map['error'] as Map)
      : const <String, Object?>{};
  final code = (err['code'] ?? '').toString();
  final serverMsg =
      _arabicCopy(_firstText(err['message']) ?? _firstText(map['message']));
  // The id WE sent keys the server row (the API uses a valid client id as given): prefer it.
  final rid = sentRequestId ?? _firstText(err['request_id']) ?? headerRequestId;
  final fields = _fields(err['fields'], map['errors']);
  final s = status ?? 0;

  String msg(String fallback) => serverMsg ?? fallback;

  switch (code) {
    case 'MAIL_UNAVAILABLE':
      return MailUnavailableFailure(msg(Ar.failMail),
          statusCode: s, requestId: rid);
    case 'IDEMPOTENCY_KEY_REUSED':
      return IdempotencyKeyReusedFailure(msg(Ar.failIdempotency),
          statusCode: s, requestId: rid);
    case 'ACCOUNT_INACTIVE':
      return AccountInactiveFailure(msg(Ar.failInactive),
          statusCode: s, requestId: rid);
    case 'RATE_LIMITED':
      return _rate(msg(Ar.failRate), retryAfterHeader, err, s, rid);
    case 'VALIDATION_FAILED':
      return ValidationFailure(msg(Ar.failValidation),
          fields: fields, statusCode: s, requestId: rid);
    case 'UNAUTHORIZED':
      return UnauthorizedFailure(msg(Ar.failUnauthorized),
          statusCode: s, requestId: rid);
    case 'FORBIDDEN':
      return ForbiddenFailure(msg(Ar.failForbidden),
          statusCode: s, requestId: rid);
    case 'NOT_FOUND':
      return NotFoundFailure(msg(Ar.failNotFound),
          statusCode: s, requestId: rid);
    case 'CONFLICT':
      return ConflictFailure(msg(Ar.failConflict),
          statusCode: s, requestId: rid);
    case 'SERVER_ERROR':
    case 'SCHEMA_OUTDATED':
      return ServerFailure(msg(Ar.failServer),
          retryAfter: _retryAfterSeconds(retryAfterHeader),
          statusCode: s,
          requestId: rid);
  }
  // No (known) code: classify by status, legacy envelopes included.
  if (s == 401) {
    return UnauthorizedFailure(msg(Ar.failUnauthorized),
        statusCode: s, requestId: rid);
  }
  if (s == 403) {
    return ForbiddenFailure(msg(Ar.failForbidden),
        statusCode: s, requestId: rid);
  }
  if (s == 404) {
    return NotFoundFailure(msg(Ar.failNotFound), statusCode: s, requestId: rid);
  }
  if (s == 409) {
    return ConflictFailure(msg(Ar.failConflict), statusCode: s, requestId: rid);
  }
  if (s == 422 || (fields.isNotEmpty && s >= 400 && s < 500)) {
    return ValidationFailure(msg(Ar.failValidation),
        fields: fields, statusCode: s, requestId: rid);
  }
  if (s == 429) {
    return _rate(msg(Ar.failRate), retryAfterHeader, err, s, rid);
  }
  if (s == 503 && serverMsg != null) {
    return ServerFailure(serverMsg,
        retryAfter: _retryAfterSeconds(retryAfterHeader),
        statusCode: s,
        requestId: rid);
  }
  if (s >= 500) {
    return ServerFailure(Ar.failServer,
        retryAfter: _retryAfterSeconds(retryAfterHeader),
        statusCode: s,
        requestId: rid);
  }
  if (s >= 400) {
    return ValidationFailure(msg(Ar.failValidation),
        fields: fields, statusCode: s, requestId: rid);
  }
  return UnknownFailure(rid ?? newReference(), statusCode: s == 0 ? null : s);
}

/// Whole seconds from a `Retry-After` header; HTTP dates and junk are ignored.
Duration? _retryAfterSeconds(String? header) {
  final n = int.tryParse((header ?? '').trim());
  return n == null || n < 0 ? null : Duration(seconds: n);
}

RateLimitedFailure _rate(String message, String? header,
    Map<String, Object?> err, int s, String? rid) {
  final secs = int.tryParse((header ?? '').trim()) ??
      (err['retry_after'] is num ? (err['retry_after'] as num).round() : null);
  return RateLimitedFailure(message,
      retryAfter: secs == null ? null : Duration(seconds: secs),
      statusCode: s,
      requestId: rid);
}

final _arabicLetter = RegExp(r'[\u0600-\u06FF]');

/// Server text reaches the user only when it is Arabic copy. Anything else (an exception
/// message, a SQL error, a framework default) is dropped and the glossary text is used.
String? _arabicCopy(String? text) =>
    text != null && _arabicLetter.hasMatch(text) ? text : null;

String? _firstText(Object? v) {
  if (v is String && v.trim().isNotEmpty) return v.trim();
  if (v is List && v.isNotEmpty) return _firstText(v.first);
  return null;
}

Map<String, List<String>> _fields(Object? current, Object? legacy) {
  final out = <String, List<String>>{};
  void add(Object? src) {
    if (src is! Map) return;
    src.forEach((k, v) {
      final msgs = v is List
          ? [for (final x in v) x.toString()]
          : (v == null ? <String>[] : [v.toString()]);
      if (msgs.isNotEmpty) out.putIfAbsent(k.toString(), () => msgs);
    });
  }

  add(current);
  add(legacy);
  return out;
}

/// Maps a transport-level Dio error (no usable HTTP response) to a [Failure].
Failure failureFromDio(DioException e) {
  final sent = sentRequestId(e.requestOptions);
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return TimeoutFailure('', sent);
    case DioExceptionType.connectionError:
      return NetworkFailure('', sent);
    case DioExceptionType.badResponse:
      final r = e.response;
      return failureFromResponse(r?.statusCode, r?.data,
          headerRequestId: r?.headers.value('x-request-id'),
          sentRequestId: sent,
          retryAfterHeader: r?.headers.value('retry-after'));
    case DioExceptionType.cancel:
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      final inner = e.error;
      // SocketException / HandshakeException surface here on some platforms.
      if (inner != null && inner is! Failure) return NetworkFailure('', sent);
      return UnknownFailure(sent ?? newReference());
  }
}

/// Short, copyable text for the support reference.
String referenceLine(String ref) => '${Ar.referenceLabel}: ${isolate(ref)}';
