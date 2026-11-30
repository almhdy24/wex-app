import '../../core/errors/failure.dart';
import '../../core/strings.dart';

enum OtpIssue {
  invalid,
  tooManyAttempts,
  nameRequired,
  mailUnavailable,
  rateLimited,
  other
}

class OtpError {
  final OtpIssue issue;
  final String message;
  final Failure failure;
  const OtpError(this.issue, this.message, this.failure);

  /// Only these make a retry button useful.
  bool get canRetry =>
      issue == OtpIssue.mailUnavailable || issue == OtpIssue.other;
}

/// Maps a failed OTP request/verify to one clear message. The API answers a wrong code with
/// a generic `otp_invalid` (422, fields.code) even for a brand-new email, so "name required"
/// only appears when the code itself was accepted.
OtpError classifyOtp(Failure f) {
  switch (f) {
    case MailUnavailableFailure():
      // The server's own friendly Arabic message, shown with a retry.
      return OtpError(OtpIssue.mailUnavailable, f.message, f);
    case RateLimitedFailure(:final retryAfter):
      final s = retryAfter?.inSeconds;
      return OtpError(OtpIssue.rateLimited,
          s == null || s <= 0 ? Ar.failRate : Ar.failRateIn(s), f);
    case ValidationFailure():
      final code = f.fieldError('code');
      if (code != null) {
        // "تجاوز عدد المحاولات" -> the code was burnt; anything else is wrong/expired.
        final tooMany = code.contains('المحاولات');
        return OtpError(tooMany ? OtpIssue.tooManyAttempts : OtpIssue.invalid,
            tooMany ? Ar.otpTooMany : Ar.otpInvalid, f);
      }
      if (f.fieldError('name') != null) {
        return OtpError(OtpIssue.nameRequired, Ar.nameNeeded, f);
      }
      return OtpError(OtpIssue.other, f.message, f);
    default:
      return OtpError(OtpIssue.other, f.message, f);
  }
}
