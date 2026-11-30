import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/utils/ttl_cache.dart';
import '../domain/search_models.dart';

class ApiSearchRepository implements SearchRepository {
  final ApiClient api;
  final TtlCache<String, Suggestions> _cache = TtlCache(maxEntries: 40);
  ApiSearchRepository(this.api);

  @override
  Future<Suggestions> suggestions(String query) {
    final q = query.trim();
    return _cache.getOrLoad(q.toLowerCase(), () async {
      final env = await api.get('/search/suggestions', query: {'q': q});
      return parseSuggestions(env.data);
    });
  }
}

/// Recent searches live on the device only.
class RecentSearchesStore {
  final KeyValueStore _kv;
  const RecentSearchesStore(this._kv);

  Future<List<String>> read() async {
    final raw = await _kv.read(LocalKeys.recentSearches);
    if (raw == null) return const [];
    try {
      final l = jsonDecode(raw);
      return l is List ? [for (final e in l) e.toString()] : const [];
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> add(String term) async {
    final next = addRecentSearch(await read(), term);
    await _kv.write(LocalKeys.recentSearches, jsonEncode(next));
    return next;
  }

  Future<List<String>> remove(String term) async {
    final next = [
      for (final s in await read())
        if (s != term) s
    ];
    await _kv.write(LocalKeys.recentSearches, jsonEncode(next));
    return next;
  }

  Future<void> clear() => _kv.remove(LocalKeys.recentSearches);
}
