import 'dart:math';

import '../../../core/errors/failure.dart';

const _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// 24 characters from `[A-Za-z0-9-]`, inside the API's 8-64 window.
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  return 'wex-${List.generate(20, (_) => _alphabet[r.nextInt(_alphabet.length)]).join()}';
}

/// True when the server definitively refused the request, so the same key must not be reused:
/// a 4xx answer other than rate limiting (429), request timeout (408) and the key-reuse error.
bool isDefinitiveRejection(Failure f) {
  if (f is NetworkFailure ||
      f is TimeoutFailure ||
      f is ServerFailure ||
      f is UnknownFailure ||
      f is MailUnavailableFailure ||
      f is RateLimitedFailure ||
      f is IdempotencyKeyReusedFailure) {
    return false;
  }
  final s = f.statusCode ?? 0;
  return s >= 400 && s < 500 && s != 408 && s != 429;
}

/// One order attempt = one idempotency key.
///
/// - The key is created on the first send and kept while the outcome is unknown (network error,
///   timeout, 5xx, 429): sending again replays the first request instead of creating a second order.
/// - It is dropped after the order was created, or after a definitive 4xx rejection (nothing was
///   created, a corrected form is a new attempt).
/// - After IDEMPOTENCY_KEY_REUSED the same payload stays blocked (an order from this key may
///   exist: the customer is sent to "My orders"); a changed payload starts a new attempt.
class IdempotencyAttempt {
  final String Function() _generate;
  String? _key;
  String? _fingerprint;
  String? _blockedFingerprint;

  IdempotencyAttempt({String Function()? generate})
      : _generate = generate ?? newIdempotencyKey;

  /// The key currently held (null between attempts); for diagnostics and tests.
  String? get heldKey => _key;

  bool isBlocked(String fingerprint) => _blockedFingerprint == fingerprint;

  /// Key to send for a payload with [fingerprint], or null when that payload is blocked.
  String? begin(String fingerprint) {
    if (isBlocked(fingerprint)) return null;
    if (_blockedFingerprint != null) {
      // The customer changed the order after being told about the earlier one.
      _blockedFingerprint = null;
      _key = null;
    }
    _fingerprint = fingerprint;
    return _key ??= _generate();
  }

  void succeeded() {
    _key = null;
    _fingerprint = null;
    _blockedFingerprint = null;
  }

  void failed(Failure f) {
    if (f is IdempotencyKeyReusedFailure) {
      _blockedFingerprint = _fingerprint;
    } else if (isDefinitiveRejection(f)) {
      _key = null;
      _fingerprint = null;
    }
  }

  void reset() {
    _key = null;
    _fingerprint = null;
    _blockedFingerprint = null;
  }
}
