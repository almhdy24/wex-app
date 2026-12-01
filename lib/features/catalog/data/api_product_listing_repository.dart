import '../../../core/network/api_client.dart';
import '../../../core/utils/ttl_cache.dart';
import '../../../data/models/product.dart';
import '../domain/catalog_query.dart';
import '../domain/facets.dart';
import '../domain/product_listing_repository.dart';

class ApiProductListingRepository implements ProductListingRepository {
  final ApiClient api;
  final TtlCache<String, Facets> _facetCache = TtlCache(maxEntries: 20);
  final TtlCache<String, CursorPage> _firstPages = TtlCache(maxEntries: 20);
  ApiProductListingRepository(this.api);

  /// First pages are cached for a minute per query (the server caches them too); load more
  /// and pull-to-refresh always go to the network. Cursors are never cached.
  @override
  Future<CursorPage> list(CatalogQuery query,
      {String? cursor, int limit = 20, bool refresh = false}) async {
    if (cursor != null) return _fetch(query, cursor, limit);
    final key = query.listQuery(limit: limit);
    if (!refresh) {
      final hit = _firstPages.get(key);
      if (hit != null) return hit;
    }
    final page = await _fetch(query, null, limit, refresh: refresh);
    _firstPages.put(key, page);
    return page;
  }

  Future<CursorPage> _fetch(CatalogQuery query, String? cursor, int limit,
      {bool refresh = false}) async {
    final env = await api.get(
        '/products?${query.listQuery(cursor: cursor, limit: limit)}',
        refresh: refresh);
    final raw = env.data;
    final items = [
      for (final e in (raw is List ? raw : const <Object?>[]))
        if (e is Map) ProductListItem.fromJson(Map<String, Object?>.from(e))
    ];
    final Map<String, Object?> meta = env.meta ?? const {};
    final next = meta['next_cursor'];
    final total = meta['total'];
    return CursorPage(
      items,
      next is String && next.isNotEmpty ? next : null,
      meta['has_more'] == true,
      total is num ? total.toInt() : null,
    );
  }

  /// Facet counts are cached for a minute per selection (the server caches them too).
  @override
  Future<Facets> facets(CatalogQuery query) =>
      _facetCache.getOrLoad(query.facetsQuery(), () async {
        final qs = query.facetsQuery();
        final env = await api
            .get(qs.isEmpty ? '/products/facets' : '/products/facets?$qs');
        return parseFacets(env.data);
      });
}
