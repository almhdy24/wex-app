import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart' show productRepositoryProvider;
import '../../../core/auth/auth_controller.dart';
import '../../../core/platform/share_service.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../data/models/product.dart';
import '../../../data/repositories/product_repository.dart';
import '../data/product_data.dart';
import '../domain/product_alert.dart';
import '../domain/product_meta.dart';
import '../domain/recently_viewed.dart';

final specSchemaRepositoryProvider = Provider<SpecSchemaRepository>(
    (ref) => SpecSchemaRepository(ref.read(serverTimeApiProvider)));

/// Grade explainers and spec groups for a product type. Failure -> [ProductMeta.empty] (the page
/// then shows no explainer and an ungrouped spec list).
final productMetaProvider =
    FutureProvider.autoDispose.family<ProductMeta, String>((ref, type) async {
  try {
    return await ref.read(specSchemaRepositoryProvider).forType(type);
  } catch (_) {
    return ProductMeta.empty;
  }
});

final alertsRepositoryProvider = Provider<AlertsRepository>(
    (ref) => ApiAlertsRepository(ref.read(serverTimeApiProvider)));

/// The signed-in customer's alerts; guests have none.
final alertsProvider = FutureProvider.autoDispose<List<ProductAlert>>((ref) {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (uid == null) return const <ProductAlert>[];
  return ref.read(alertsRepositoryProvider).list();
});

final shareServiceProvider =
    Provider<ShareService>((ref) => const ChannelShareService());

class RecentlyViewedController extends StateNotifier<List<ProductListItem>> {
  final RecentlyViewedStore _store;
  RecentlyViewedController(this._store) : super(const []) {
    _store.read().then((l) {
      if (mounted && state.isEmpty) state = l;
    });
  }

  Future<void> add(ProductListItem p) async {
    state = addRecentlyViewed(state, p);
    await _store.write(state);
  }

  Future<void> clear() async {
    state = const [];
    await _store.write(const []);
  }
}

final recentlyViewedProvider =
    StateNotifierProvider<RecentlyViewedController, List<ProductListItem>>(
        (ref) {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return RecentlyViewedController(
      RecentlyViewedStore(ref.read(keyValueStoreProvider)));
});

/// Most devices the "similar devices" rail shows.
const similarMax = 6;

/// Same-category devices without the current one, at most [max], in the server's order.
List<ProductListItem> similarProducts(List<ProductListItem> all,
        {required int excludeId, int max = similarMax}) =>
    [
      for (final p in all)
        if (p.id != excludeId) p
    ].take(max).toList();

/// Devices of the same category as a product (`GET /products?category=<id>`, the API's own
/// category filter): key = (category id, current product id). Any failure or no category gives an
/// empty list, so the section is simply not drawn.
final similarProductsProvider = FutureProvider.autoDispose
    .family<List<ProductListItem>, ({int? categoryId, int excludeId})>(
        (ref, key) async {
  final cat = key.categoryId;
  if (cat == null) return const [];
  try {
    // one more than needed: the current product may be among the answers
    final page = await ref
        .read(productRepositoryProvider)
        .list(ProductQuery(category: '$cat', perPage: similarMax + 1));
    return similarProducts(page.items, excludeId: key.excludeId);
  } catch (_) {
    return const [];
  }
});
