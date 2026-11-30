import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../cart/cart_controller.dart';
import '../data/api_account_repository.dart';
import '../domain/account_deletion.dart';

final accountRepositoryProvider = Provider<AccountRepository>(
    (ref) => ApiAccountRepository(ref.read(serverTimeApiProvider)));

enum DeletionStep { intro, codeSent, done }

class DeletionState {
  final DeletionStep step;
  final bool busy;
  final Failure? error;
  final DateTime? resendAt;
  final DeletionResult? result;
  const DeletionState({
    this.step = DeletionStep.intro,
    this.busy = false,
    this.error,
    this.resendAt,
    this.result,
  });

  DeletionState copyWith({
    DeletionStep? step,
    bool? busy,
    Failure? error,
    bool clearError = false,
    DateTime? resendAt,
    DeletionResult? result,
  }) =>
      DeletionState(
        step: step ?? this.step,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
        resendAt: resendAt ?? this.resendAt,
        result: result ?? this.result,
      );
}

/// Account deletion: re-authenticate (emailed code or Google), request, forget the session here.
/// The server revokes every session on success, so the device is signed out locally and the
/// account's data on the device is cleared.
class DeletionController extends StateNotifier<DeletionState> {
  final Ref _ref;
  final AccountRepository _repo;
  final DateTime Function() _now;
  static const resendGap = Duration(seconds: 60);

  DeletionController(this._ref, this._repo, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const DeletionState());

  /// Seconds left before another code may be requested (0 = now).
  int resendWait() {
    final at = state.resendAt;
    if (at == null) return 0;
    final left = at.difference(_now()).inSeconds;
    return left < 0 ? 0 : left;
  }

  Future<void> sendCode() async {
    if (state.busy) return;
    if (resendWait() > 0) {
      state = state.copyWith(
          error: RateLimitedFailure(Ar.failRateIn(resendWait())));
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _repo.sendDeletionCode();
      state = state.copyWith(
          busy: false,
          step: DeletionStep.codeSent,
          resendAt: _now().add(resendGap));
    } on ApiException catch (e) {
      final f = e.failure;
      state = state.copyWith(
        busy: false,
        error: f,
        resendAt: f is RateLimitedFailure && f.retryAfter != null
            ? _now().add(f.retryAfter!)
            : null,
      );
    }
  }

  Future<bool> confirmWithCode(String code) async {
    final c = code.trim();
    if (!isValidDeletionCode(c)) {
      state = state.copyWith(
          error: const ValidationFailure(Ar.verifyCodeLen, fields: {
        'code': [Ar.verifyCodeLen]
      }));
      return false;
    }
    return _request(code: c);
  }

  Future<bool> confirmWithGoogle() async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearError: true);
    final token =
        await _ref.read(authControllerProvider.notifier).requestGoogleIdToken();
    if (token == null) {
      state = state.copyWith(
          busy: false, error: const ValidationFailure(Ar.deleteGoogleFailed));
      return false;
    }
    return _request(idToken: token);
  }

  Future<bool> _request({String? code, String? idToken}) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final r = await _repo.requestDeletion(code: code, idToken: idToken);
      _ref.read(cartControllerProvider.notifier).clear();
      await _ref.read(authControllerProvider.notifier).signOutLocally();
      state = state.copyWith(busy: false, step: DeletionStep.done, result: r);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(busy: false, error: e.failure);
      return false;
    }
  }
}

final deletionControllerProvider =
    StateNotifierProvider.autoDispose<DeletionController, DeletionState>(
        (ref) => DeletionController(ref, ref.read(accountRepositoryProvider)));

/// Cancels a pending deletion for the signed-in customer and refreshes the profile.
Future<Failure?> cancelPendingDeletion(WidgetRef ref) async {
  try {
    await ref.read(accountRepositoryProvider).cancelDeletion();
    await ref.read(authControllerProvider.notifier).refreshProfile();
    return null;
  } on ApiException catch (e) {
    return e.failure;
  }
}

/// Loads the export and returns it as readable JSON text.
Future<String> loadExportText(WidgetRef ref) async =>
    exportToJsonText(await ref.read(accountRepositoryProvider).exportData());
