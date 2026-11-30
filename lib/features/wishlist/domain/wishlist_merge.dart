import '../../../core/errors/failure.dart';
import '../../../core/network/api_exception.dart';

/// What to send after sign-in: the server list stays first, the guest's extra items follow.
class WishlistMergePlan {
  /// Guest items the server does not have yet, in the order the guest saved them.
  final List<int> toAdd;

  /// Server items followed by [toAdd]: the list as it will look once everything is confirmed.
  final List<int> merged;
  const WishlistMergePlan(this.toAdd, this.merged);
}

WishlistMergePlan planWishlistMerge(
    {required List<int> server, required List<int> local}) {
  final seen = {...server};
  final toAdd = <int>[];
  for (final id in local) {
    if (seen.add(id)) toAdd.add(id);
  }
  return WishlistMergePlan(toAdd, [...server, ...toAdd]);
}

class WishlistMergeResult {
  /// Confirmed by the server (the local copy of these can go).
  final List<int> added;

  /// Products the server says no longer exist (dropped for good).
  final List<int> gone;

  /// Not confirmed: they stay in the local list for the next attempt.
  final List<int> remaining;

  /// Why the run stopped early; null when everything was confirmed.
  final Failure? failure;
  const WishlistMergeResult(
      this.added, this.gone, this.remaining, this.failure);

  bool get complete => remaining.isEmpty;
}

/// Sends [toAdd] one by one (never in parallel: the API is on a small shared host). Stops at the
/// first failure that is not "product gone"; everything not confirmed is reported in
/// [WishlistMergeResult.remaining] so the caller keeps it locally.
Future<WishlistMergeResult> runWishlistMerge({
  required List<int> toAdd,
  required Future<void> Function(int productId) add,
  void Function(int added, int remaining)? onProgress,
}) async {
  final added = <int>[];
  final gone = <int>[];
  Failure? failure;
  for (var i = 0; i < toAdd.length; i++) {
    final id = toAdd[i];
    try {
      await add(id);
      added.add(id);
    } on ApiException catch (e) {
      if (e.failure is NotFoundFailure) {
        gone.add(id);
      } else {
        failure = e.failure;
        break;
      }
    }
    onProgress?.call(added.length, toAdd.length - added.length - gone.length);
  }
  final done = {...added, ...gone};
  return WishlistMergeResult(
      added,
      gone,
      [
        for (final id in toAdd)
          if (!done.contains(id)) id
      ],
      failure);
}
