import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/product.dart';
import '../data/api_product_listing_repository.dart';
import '../domain/catalog_query.dart';
import '../domain/facets.dart';
import '../domain/product_listing_repository.dart';

const catalogPageSize = 20;

class CatalogState {
  final CatalogQuery query;
  final List<ProductListItem> items;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final int total;
  final String? nextCursor;
  final Failure? error;

  /// A failed "load more" (the list stays; the footer offers a retry).
  final Failure? moreError;

  const CatalogState({
    this.query = const CatalogQuery(),
    this.items = const [],
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.total = 0,
    this.nextCursor,
    this.error,
    this.moreError,
  });

  CatalogState copyWith({
    CatalogQuery? query,
    List<ProductListItem>? items,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    int? total,
    String? nextCursor,
    bool clearCursor = false,
    Failure? error,
    bool clearError = false,
    Failure? moreError,
    bool clearMoreError = false,
  }) =>
      CatalogState(
        query: query ?? this.query,
        items: items ?? this.items,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        hasMore: hasMore ?? this.hasMore,
        total: total ?? this.total,
        nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
        error: clearError ? null : (error ?? this.error),
        moreError: clearMoreError ? null : (moreError ?? this.moreError),
      );
}

/// Owns the store query (no URL state), the loaded pages and the cursor.
/// A cursor the server no longer accepts (422 on `cursor`) restarts from the first page.
class CatalogController extends StateNotifier<CatalogState> {
  final ProductListingRepository _repo;
  int _reqId = 0;

  CatalogController(this._repo, CatalogQuery initial)
      : super(CatalogState(query: initial)) {
    _loadFirst();
  }

  Future<void> _loadFirst({bool refresh = false}) async {
    final req = ++_reqId;
    state = state.copyWith(
        loading: true,
        loadingMore: false,
        clearError: true,
        clearMoreError: true,
        clearCursor: true);
    try {
      final page = await _repo.list(state.query,
          limit: catalogPageSize, refresh: refresh);
      if (req != _reqId || !mounted) return;
      state = state.copyWith(
        items: page.items,
        loading: false,
        hasMore: page.hasMore && page.nextCursor != null,
        total: page.total ?? page.items.length,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
      );
    } on ApiException catch (e) {
      if (req != _reqId || !mounted) return;
      state = state.copyWith(loading: false, error: e.failure, items: const []);
    } catch (e, st) {
      if (req != _reqId || !mounted) return;
      AppLog.e('catalog load failed', e, st);
      state = state.copyWith(
          loading: false,
          items: const [],
          error: UnknownFailure(newReference()));
    }
  }

  Future<void> loadMore() async {
    if (state.loadingMore || state.loading || !state.hasMore) return;
    final cursor = state.nextCursor;
    if (cursor == null) return;
    final req = ++_reqId;
    state = state.copyWith(loadingMore: true, clearMoreError: true);
    try {
      final page =
          await _repo.list(state.query, cursor: cursor, limit: catalogPageSize);
      if (req != _reqId || !mounted) return;
      // De-duplicate: a product that moved between pages must not show twice.
      final seen = {for (final p in state.items) p.id};
      state = state.copyWith(
        items: [
          ...state.items,
          for (final p in page.items)
            if (seen.add(p.id)) p
        ],
        loadingMore: false,
        hasMore: page.hasMore && page.nextCursor != null,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
      );
    } on ApiException catch (e) {
      if (req != _reqId || !mounted) return;
      if (isStaleCursor(e.failure)) {
        await _loadFirst(refresh: true);
        return;
      }
      state = state.copyWith(loadingMore: false, moreError: e.failure);
    } catch (e, st) {
      if (req != _reqId || !mounted) return;
      AppLog.e('catalog load more failed', e, st);
      state = state.copyWith(
          loadingMore: false, moreError: UnknownFailure(newReference()));
    }
  }

  void _set(CatalogQuery q) {
    state = state.copyWith(query: q);
    _loadFirst();
  }

  void setSearch(String text) {
    final t = text.trim();
    if (t == state.query.search) return;
    _set(state.query.copyWith(search: t));
  }

  void setType(String? type) => _set(type == null
      ? state.query.copyWith(clearType: true)
      : state.query.copyWith(type: type));

  void setSort(String sort) {
    if (sort == state.query.sort) return;
    _set(state.query.copyWith(sort: sort));
  }

  /// Applies the filter part of [draft] (brand, condition, price, stock, spec).
  void applyFilters(CatalogQuery draft) =>
      _set(state.query.withFiltersFrom(draft));

  /// Replaces the whole query in ONE load (category links, brand suggestions).
  void resetTo(CatalogQuery q) => _set(q);

  void removeFilter(String id) => _set(state.query.without(id));
  void clearFilters() => _set(state.query.clearFilters());

  /// Keeps the typed text and filters; used by the pull-to-refresh and the retry button.
  Future<void> refresh() => _loadFirst(refresh: true);
}

/// 422 with an error on the `cursor` field.
bool isStaleCursor(Failure f) =>
    f is ValidationFailure && f.fieldError('cursor') != null;

final productListingRepositoryProvider = Provider<ProductListingRepository>(
    (ref) => ApiProductListingRepository(ref.read(serverTimeApiProvider)));

/// One catalog per tab: the screen builds its provider key from the arguments it got.
final catalogControllerProvider = StateNotifierProvider.autoDispose
    .family<CatalogController, CatalogState, CatalogQuery>(
  (ref, initial) =>
      CatalogController(ref.read(productListingRepositoryProvider), initial),
);

/// Facets for the committed query (counts under the current selection).
final facetsProvider = FutureProvider.autoDispose.family<Facets, CatalogQuery>(
    (ref, q) => ref.read(productListingRepositoryProvider).facets(q));
