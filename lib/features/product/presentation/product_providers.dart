import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/platform/share_service.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../data/models/product.dart';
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
