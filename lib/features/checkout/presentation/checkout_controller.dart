import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../../core/utils/launchers.dart';
import '../../../data/models/cart_quote.dart';
import '../../cart/cart_controller.dart';
import '../domain/checkout_rules.dart';
import '../domain/idempotency_attempt.dart';

/// Applied coupon (shown as a line in the summary).
class AppliedCoupon {
  final String code;
  final int discountSdg;
  const AppliedCoupon(this.code, this.discountSdg);
}

class CheckoutState {
  final AppliedCoupon? coupon;
  final bool couponBusy;

  /// Inline message under the coupon field (from `error.fields.coupon_code`).
  final String? couponError;
  final bool submitting;

  /// Set when the last attempt ended in a state the customer must read (reused key, order limit).
  final Failure? notice;
  const CheckoutState({
    this.coupon,
    this.couponBusy = false,
    this.couponError,
    this.submitting = false,
    this.notice,
  });

  CheckoutState copyWith({
    AppliedCoupon? coupon,
    bool clearCoupon = false,
    bool? couponBusy,
    String? couponError,
    bool clearCouponError = false,
    bool? submitting,
    Failure? notice,
    bool clearNotice = false,
  }) =>
      CheckoutState(
        coupon: clearCoupon ? null : (coupon ?? this.coupon),
        couponBusy: couponBusy ?? this.couponBusy,
        couponError:
            clearCouponError ? null : (couponError ?? this.couponError),
        submitting: submitting ?? this.submitting,
        notice: clearNotice ? null : (notice ?? this.notice),
      );
}

/// Outcome of [CheckoutController.submit].
class SubmitResult {
  final String? orderNumber;
  final Failure? failure;
  const SubmitResult.created(String this.orderNumber) : failure = null;
  const SubmitResult.failed(Failure this.failure) : orderNumber = null;
  bool get ok => orderNumber != null;
}

class CheckoutController extends StateNotifier<CheckoutState> {
  final Ref _ref;
  final IdempotencyAttempt _attempt;
  CheckoutController(this._ref, this._attempt) : super(const CheckoutState());

  /// Checks [raw] on the server and, when usable, keeps it for the quote and the order.
  /// Signed-in customers go through /coupons/validate (per-user limit included); guests through
  /// the public quote (the per-user limit is only enforced when the order is placed).
  Future<void> applyCoupon(String raw, QuoteArgs base) async {
    final code = normalizeCoupon(raw);
    if (code.isEmpty) {
      state = state.copyWith(couponError: Ar.couponEmpty);
      return;
    }
    state = state.copyWith(couponBusy: true, clearCouponError: true);
    try {
      final repo = _ref.read(cartRepositoryProvider);
      final signedIn = _ref.read(authControllerProvider).isAuthenticated;
      final args = QuoteArgs(base.items,
          deliveryType: base.deliveryType, zoneId: base.zoneId);
      final quote = signedIn
          ? await repo.validateCoupon(code, args)
          : await repo.quote(QuoteArgs(base.items,
              deliveryType: base.deliveryType,
              zoneId: base.zoneId,
              couponCode: code));
      final c = quote.coupon;
      if (c == null || !c.valid) {
        state = state.copyWith(
            couponBusy: false, couponError: c?.message ?? Ar.couponInvalid);
        return;
      }
      state = state.copyWith(
          couponBusy: false,
          coupon: AppliedCoupon(c.code.isEmpty ? code : c.code, c.discountSdg));
    } on ApiException catch (e) {
      final f = e.failure;
      state = state.copyWith(
          couponBusy: false,
          couponError: f.fieldError('coupon_code') ??
              (f is ValidationFailure ? Ar.couponInvalid : f.message));
    } catch (e, st) {
      AppLog.e('coupon check failed', e, st);
      state =
          state.copyWith(couponBusy: false, couponError: Ar.couponUnavailable);
    }
  }

  void removeCoupon() =>
      state = state.copyWith(clearCoupon: true, clearCouponError: true);

  /// The quote no longer accepts the coupon (cart or delivery changed): drop it and say why.
  void couponRejected(String? message) => state = state.copyWith(
      clearCoupon: true, couponError: message ?? Ar.couponInvalid);

  void clearNotice() => state = state.copyWith(clearNotice: true);

  /// Places the order. One idempotency key per attempt: kept after a network failure so a retry
  /// replays the first request, dropped after a definitive 4xx rejection.
  Future<SubmitResult> submit(OrderRequest req) async {
    final key = _attempt.begin(req.fingerprint);
    if (key == null) {
      const f = IdempotencyKeyReusedFailure(Ar.failIdempotency);
      state = state.copyWith(notice: f);
      return const SubmitResult.failed(f);
    }
    // Leaving the screen while the request is in flight must not lose the outcome: the order may
    // exist, so the cart is cleared here and the attempt bookkeeping still runs.
    final keepAlive = _ref.keepAlive();
    state = state.copyWith(submitting: true, clearNotice: true);
    try {
      final order = await _ref
          .read(orderRepositoryProvider)
          .create(req, idempotencyKey: key);
      _attempt.succeeded();
      _ref.read(cartControllerProvider.notifier).clear();
      if (mounted) state = state.copyWith(submitting: false, clearCoupon: true);
      return SubmitResult.created((order['order_number'] ?? '').toString());
    } on ApiException catch (e) {
      final f = e.failure;
      _attempt.failed(f);
      final couponErr = f.fieldError('coupon_code');
      if (mounted) {
        state = state.copyWith(
          submitting: false,
          couponError: couponErr,
          clearCoupon: couponErr != null,
          notice: (f is IdempotencyKeyReusedFailure || isOpenOrdersLimit(f))
              ? f
              : null,
        );
      }
      return SubmitResult.failed(f);
    } catch (e, st) {
      AppLog.e('create order failed', e, st);
      if (mounted) state = state.copyWith(submitting: false);
      return SubmitResult.failed(UnknownFailure(newReference()));
    } finally {
      keepAlive.close();
    }
  }
}

/// Survives leaving and re-entering the checkout (a failed attempt keeps its key); a different
/// signed-in user starts clean.
final idempotencyAttemptProvider = Provider<IdempotencyAttempt>((ref) {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return IdempotencyAttempt();
});

final checkoutControllerProvider =
    StateNotifierProvider.autoDispose<CheckoutController, CheckoutState>(
        (ref) =>
            CheckoutController(ref, ref.watch(idempotencyAttemptProvider)));

/// Opens WhatsApp with a prefilled text (test seam; the real one is the url_launcher helper).
final whatsAppOpenerProvider =
    Provider<Future<void> Function(String number, {String? text})>(
        (ref) => openWhatsApp);
