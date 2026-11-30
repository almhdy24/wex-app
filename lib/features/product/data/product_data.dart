import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/utils/ttl_cache.dart';
import '../../../data/models/product.dart';
import '../domain/product_alert.dart';
import '../domain/product_meta.dart';

/// GET /spec-schema (public, cached on the server): grade explainers and field groups.
class SpecSchemaRepository {
  final ApiClient api;
  final TtlCache<String, ProductMeta> _cache =
      TtlCache(ttl: const Duration(minutes: 10), maxEntries: 6);
  SpecSchemaRepository(this.api);

  Future<ProductMeta> forType(String type) => _cache.getOrLoad(type, () async {
        final env = await api.get('/spec-schema', query: {
          if (RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(type)) 'type': type
        });
        return parseProductMeta(env.data, env.meta);
      });
}

class ApiAlertsRepository implements AlertsRepository {
  final ApiClient api;
  ApiAlertsRepository(this.api);

  @override
  Future<List<ProductAlert>> list() async {
    final env = await api.get('/alerts');
    final raw = env.data;
    return [
      for (final e in (raw is List ? raw : const <Object?>[]))
        if (e is Map) ProductAlert.fromJson(Map<String, Object?>.from(e))
    ];
  }

  @override
  Future<ProductAlert> create(int productId, AlertType type,
      {int? targetPriceSdg}) async {
    final env = await api.post('/alerts', body: {
      'product_id': productId,
      'type': type.wire,
      if (targetPriceSdg != null) 'target_price': targetPriceSdg,
    });
    final d = env.data;
    return d is Map
        ? ProductAlert.fromJson(Map<String, Object?>.from(d))
        : ProductAlert(0, productId, type, targetPriceSdg, false);
  }

  @override
  Future<void> delete(int id) async {
    await api.delete('/alerts/$id');
  }
}

/// Recently viewed products, on the device only.
class RecentlyViewedStore {
  final KeyValueStore _kv;
  const RecentlyViewedStore(this._kv);

  Future<List<ProductListItem>> read() async {
    final raw = await _kv.read(LocalKeys.recentlyViewed);
    if (raw == null) return const [];
    try {
      final l = jsonDecode(raw);
      return [
        if (l is List)
          for (final e in l)
            if (e is Map) ProductListItem.fromJson(Map<String, Object?>.from(e))
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> write(List<ProductListItem> items) => items.isEmpty
      ? _kv.remove(LocalKeys.recentlyViewed)
      : _kv.write(LocalKeys.recentlyViewed,
          jsonEncode([for (final p in items) p.toJson()]));
}
