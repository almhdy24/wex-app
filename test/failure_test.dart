import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/features/auth/otp_errors.dart';

Map<String, Object?> err(String code, String message,
        {Map<String, Object?> fields = const {}, String rid = 'req-1'}) =>
    {
      'success': false,
      'message': message,
      'error': {
        'code': code,
        'message': message,
        'fields': fields,
        'request_id': rid
      },
    };

void main() {
  group('failureFromResponse (v1 contract)', () {
    test('validation carries field messages', () {
      final f = failureFromResponse(
          422,
          err('VALIDATION_FAILED', 'تحقق من الحقول', fields: {
            'contact_phone': ['رقم غير صحيح'],
            'name': 'مطلوب',
          }));
      expect(f, isA<ValidationFailure>());
      expect(f.fieldError('contact_phone'), 'رقم غير صحيح');
      expect(f.fieldError('name'), 'مطلوب');
      expect(f.fieldErrors.keys, containsAll(['contact_phone', 'name']));
      expect(f.requestId, 'req-1');
    });

    test('one class per code', () {
      expect(failureFromResponse(401, err('UNAUTHORIZED', 'x')),
          isA<UnauthorizedFailure>());
      expect(failureFromResponse(403, err('ACCOUNT_INACTIVE', 'x')),
          isA<AccountInactiveFailure>());
      expect(failureFromResponse(403, err('FORBIDDEN', 'x')),
          isA<ForbiddenFailure>());
      expect(failureFromResponse(404, err('NOT_FOUND', 'x')),
          isA<NotFoundFailure>());
      expect(failureFromResponse(409, err('CONFLICT', 'x')),
          isA<ConflictFailure>());
      expect(failureFromResponse(409, err('IDEMPOTENCY_KEY_REUSED', 'x')),
          isA<IdempotencyKeyReusedFailure>());
      expect(failureFromResponse(503, err('MAIL_UNAVAILABLE', 'x')),
          isA<MailUnavailableFailure>());
      final s = failureFromResponse(500, err('SERVER_ERROR', 'x', rid: 'abc'));
      expect(s, isA<ServerFailure>());
      expect(s.requestId, 'abc');
      expect(s.reference, 'abc');
    });

    test('rate limit parses Retry-After', () {
      final f = failureFromResponse(429, err('RATE_LIMITED', 'x'),
          retryAfterHeader: '42');
      expect(f, isA<RateLimitedFailure>());
      expect((f as RateLimitedFailure).retryAfter, const Duration(seconds: 42));
      expect(f.retryable, isTrue);
    });

    test('MAIL_UNAVAILABLE shows the server friendly message', () {
      final f = failureFromResponse(
          503, err('MAIL_UNAVAILABLE', 'تعذّر إرسال البريد الآن'));
      expect(f.message, 'تعذّر إرسال البريد الآن');
      expect(f.retryable, isTrue);
    });

    test('server message wins, glossary copy is the fallback', () {
      expect(
          failureFromResponse(404, err('NOT_FOUND', 'الطلب غير موجود')).message,
          'الطلب غير موجود');
      expect(
          failureFromResponse(404, {
            'error': {'code': 'NOT_FOUND'}
          }).message,
          'تعذّر العثور على ما طلبته.');
    });

    test('server text that is not Arabic copy (exception text) never surfaces',
        () {
      for (final (status, code) in [
        (500, 'SERVER_ERROR'),
        (503, ''),
        (404, 'NOT_FOUND'),
        (403, 'FORBIDDEN'),
        (409, 'CONFLICT'),
      ]) {
        final f = failureFromResponse(
            status,
            err(code, 'SQLSTATE[42S02]: Base table not found in Model.php:88',
                rid: 'r1'));
        expect(f.message, matches(RegExp(r'[\u0600-\u06FF]')),
            reason: '$status $code');
        expect(f.message, isNot(contains('SQLSTATE')), reason: '$status');
      }
      // Arabic server copy still wins.
      expect(
          failureFromResponse(404, err('NOT_FOUND', 'الطلب غير موجود')).message,
          'الطلب غير موجود');
    });

    test('legacy {message, errors} envelope is understood', () {
      final f = failureFromResponse(422, {
        'success': false,
        'message': 'بيانات غير صحيحة',
        'errors': {'email': 'بريد غير صحيح'}
      });
      expect(f, isA<ValidationFailure>());
      expect(f.fieldError('email'), 'بريد غير صحيح');
      expect(failureFromResponse(401, {'message': 'x'}),
          isA<UnauthorizedFailure>());
    });

    test('masked 500 never says "unexpected error"; a reference is available',
        () {
      final f = failureFromResponse(500, err('SERVER_ERROR', ''));
      expect(f.message, isNot('تعذّر إكمال العملية. أعد المحاولة بعد قليل.'));
      expect(f.reference, isNotNull);
    });

    test('truly unknown shows the generic text WITH a reference id', () {
      final f = failureFromResponse(null, 'not json');
      expect(f, isA<UnknownFailure>());
      expect(f.message, 'تعذّر إكمال العملية. أعد المحاولة بعد قليل.');
      expect(f.reference, isNotEmpty);
      final g = failureOf(StateError('boom'));
      expect(g, isA<UnknownFailure>());
      expect(g.reference, isNotEmpty);
    });
  });

  group('transport errors', () {
    DioException de(DioExceptionType t, [Object? error]) => DioException(
        requestOptions: RequestOptions(path: '/x'), type: t, error: error);

    test('timeouts', () {
      for (final t in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        expect(failureFromDio(de(t)), isA<TimeoutFailure>());
      }
    });
    test('connection error / socket failure is a NetworkFailure', () {
      expect(failureFromDio(de(DioExceptionType.connectionError)),
          isA<NetworkFailure>());
      expect(failureFromDio(de(DioExceptionType.unknown, Exception('socket'))),
          isA<NetworkFailure>());
    });
  });

  group('OTP error mapping', () {
    ValidationFailure v(String field, String msg) =>
        ValidationFailure('x', fields: {
          field: [msg]
        });

    test('wrong / expired code', () {
      final e = classifyOtp(v('code', 'الرمز غير صحيح أو منتهي الصلاحية'));
      expect(e.issue, OtpIssue.invalid);
    });
    test('too many attempts', () {
      final e = classifyOtp(
          v('code', 'تم تجاوز عدد المحاولات المسموحة، يرجى طلب رمز جديد'));
      expect(e.issue, OtpIssue.tooManyAttempts);
    });
    test('a wrong code for a NEW email is generic invalid, not "name required"',
        () {
      // The API now answers otp_invalid first (fields.code) even without a name.
      final e = classifyOtp(const ValidationFailure('x', fields: {
        'code': ['الرمز غير صحيح أو منتهي الصلاحية'],
        'name': ['مطلوب'],
      }));
      expect(e.issue, OtpIssue.invalid);
    });
    test('name required only when the code itself was accepted', () {
      expect(
          classifyOtp(v('name', 'الاسم مطلوب')).issue, OtpIssue.nameRequired);
    });
    test('mail unavailable keeps the server message and can retry', () {
      final e = classifyOtp(const MailUnavailableFailure('رسالة الخادم'));
      expect(e.issue, OtpIssue.mailUnavailable);
      expect(e.message, 'رسالة الخادم');
      expect(e.canRetry, isTrue);
    });
    test('rate limited shows the wait', () {
      final e = classifyOtp(
          const RateLimitedFailure('x', retryAfter: Duration(seconds: 30)));
      expect(e.issue, OtpIssue.rateLimited);
      expect(e.message, contains('30'));
    });
  });
}
