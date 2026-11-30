import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/strings.dart';
import '../../../data/models/product.dart';
import '../../../ui/app_toast.dart';
import '../data/api_wishlist_repository.dart';
import '../data/local_wishlist_store.dart';
import '../domain/wishlist_merge.dart';
import '../domain/wishlist_repository.dart';

/// Same cap as the server (WishlistService::MAX_ITEMS).
const wishlistMax = 200;

class WishlistState {
  final List<ProductListItem> items;
  final bool loading;
  final Failure? error;

  /// True while the guest's list is being sent after sign-in.
  final bool merging;
  const WishlistState(
      {this.items = const [],
      this.loading = true,
      this.error,
      this.merging = false});

  bool contains(int productId) => items.any((p) => p.id == productId);

  WishlistState copyWith(
          {List<ProductListItem>? items,
          bool? loading,
          Failure? error,
          bool clearError = false,
          bool? merging}) =>
      WishlistState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        merging: merging ?? this.merging,
      );
}

/// Favourites for guests (device) and signed-in customers (server). The two never mix except
/// once, right after sign-in: the server list wins the order, the guest's items are added one by
/// one and stay on the device until the server confirmed each of them.
class WishlistController extends StateNotifier<WishlistState> {
  final WishlistRepository _remote;
  final LocalWishlistStore _local;
  final bool signedIn;
  final void Function(WishlistMergeResult)? onMerged;

  WishlistController(this._remote, this._local,
      {required this.signedIn, this.onMerged})
      : super(const WishlistState()) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      if (!signedIn) {
        final items = await _local.read();
        if (mounted) state = state.copyWith(items: items, loading: false);
        return;
      }
      final server = await _remote.fetch();
      if (!mounted) return;
      state = state.copyWith(items: server, loading: false);
      await _mergeGuestList(server);
    } on ApiException catch (e) {
      if (mounted) state = state.copyWith(loading: false, error: e.failure);
    }
  }

  Future<void> _mergeGuestList(List<ProductListItem> server) async {
    final guest = await _local.read();
    if (guest.isEmpty || !mounted) return;
    final plan = planWishlistMerge(
        server: [for (final p in server) p.id],
        local: [for (final p in guest) p.id]);
    // Items the server already has are confirmed by definition: drop them locally.
    final byId = {for (final p in guest) p.id: p};
    if (plan.toAdd.isEmpty) {
      await _local.clear();
      return;
    }
    state = state.copyWith(merging: true);
    final room = wishlistMax - server.length;
    final batch = plan.toAdd.take(room < 0 ? 0 : room).toList();
    final result = await runWishlistMerge(
      toAdd: batch,
      add: _remote.add,
    );
    final overflow = plan.toAdd.skip(batch.length).toList();
    final remaining = [...result.remaining, ...overflow];
    await _local.write([
      for (final id in remaining)
        if (byId[id] != null) byId[id]!
    ]);
    if (!mounted) return;
    state = state.copyWith(items: [
      ...server,
      for (final id in result.added)
        if (byId[id] != null) byId[id]!
    ], merging: false);
    onMerged?.call(WishlistMergeResult(
        result.added,
        result.gone,
        remaining,
        result.failure ??
            (overflow.isEmpty
                ? null
                : const ConflictFailure(Ar.wishlistFull))));
  }

  /// Adds or removes [p]. Optimistic; returns the failure when the change was rolled back.
  Future<Failure?> toggle(ProductListItem p) async {
    final had = state.contains(p.id);
    if (!had && state.items.length >= wishlistMax) {
      return const ConflictFailure(Ar.wishlistFull);
    }
    _apply(p, add: !had);
    if (!signedIn) {
      await _local.write(state.items);
      return null;
    }
    try {
      if (had) {
        await _remote.remove(p.id);
      } else {
        await _remote.add(p.id);
      }
      return null;
    } on ApiException catch (e) {
      if (mounted) _apply(p, add: had);
      return e.failure;
    }
  }

  void _apply(ProductListItem p, {required bool add}) {
    if (!mounted) return;
    final rest = state.items.where((e) => e.id != p.id).toList();
    state = state.copyWith(items: add ? [p, ...rest] : rest);
  }
}

final wishlistRepositoryProvider = Provider<WishlistRepository>(
    (ref) => ApiWishlistRepository(ref.read(serverTimeApiProvider)));

final keyValueStoreProvider =
    Provider<KeyValueStore>((ref) => const PrefsKeyValueStore());

final localWishlistStoreProvider = Provider<LocalWishlistStore>(
    (ref) => KeyValueWishlistStore(ref.read(keyValueStoreProvider)));

String mergeReportText(WishlistMergeResult r) => r.complete
    ? Ar.wishlistMerged(r.added.length)
    : Ar.wishlistMergeProgress(r.added.length, r.remaining.length);

/// Rebuilt on sign-in and sign-out, so each side starts from its own source of truth.
final wishlistProvider =
    StateNotifierProvider<WishlistController, WishlistState>((ref) {
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  return WishlistController(
    ref.read(wishlistRepositoryProvider),
    ref.read(localWishlistStoreProvider),
    signedIn: userId != null,
    onMerged: (r) {
      if (r.added.isEmpty && r.remaining.isEmpty) return;
      AppToast.info(null, mergeReportText(r));
    },
  );
});
