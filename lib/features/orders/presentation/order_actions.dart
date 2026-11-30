import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../checkout/domain/idempotency_attempt.dart';

/// Reorder with its own idempotency key per source order: tapping again after a lost answer
/// replays the first request instead of creating a second order.
class ReorderController {
  final Ref _ref;
  final Map<String, IdempotencyAttempt> _attempts = {};
  ReorderController(this._ref);

  Future<({String? orderNumber, Failure? failure})> reorder(
      String number) async {
    final attempt = _attempts.putIfAbsent(number, IdempotencyAttempt.new);
    final key = attempt.begin('reorder:$number');
    if (key == null) {
      return (
        orderNumber: null,
        failure:
            const IdempotencyKeyReusedFailure(Ar.reorderUsed, statusCode: 409)
      );
    }
    try {
      final o = await _ref
          .read(orderRepositoryProvider)
          .reorder(number, idempotencyKey: key);
      attempt.succeeded();
      final n = (o['order_number'] ?? '').toString();
      return (orderNumber: n.isEmpty ? null : n, failure: null);
    } on ApiException catch (e) {
      // Reuse cannot mean a different body here: the source order was already reordered.
      if (e.failure is IdempotencyKeyReusedFailure) {
        attempt.reset();
      } else {
        attempt.failed(e.failure);
      }
      return (orderNumber: null, failure: e.failure);
    }
  }
}

final reorderControllerProvider = Provider<ReorderController>((ref) {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ReorderController(ref);
});
