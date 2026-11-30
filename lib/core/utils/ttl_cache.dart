/// Tiny in-memory cache for GET results (the API is on a small shared host: identical requests
/// within [ttl] are answered from here). Oldest entries go first when [maxEntries] is reached.
class TtlCache<K, V> {
  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _now;
  final _entries = <K, (DateTime, V)>{};

  TtlCache(
      {this.ttl = const Duration(seconds: 60),
      this.maxEntries = 40,
      DateTime Function()? now})
      : _now = now ?? DateTime.now;

  V? get(K key) {
    final e = _entries[key];
    if (e == null) return null;
    if (_now().difference(e.$1) > ttl) {
      _entries.remove(key);
      return null;
    }
    return e.$2;
  }

  void put(K key, V value) {
    _entries.remove(key);
    if (_entries.length >= maxEntries) _entries.remove(_entries.keys.first);
    _entries[key] = (_now(), value);
  }

  /// Returns the cached value or loads (and caches) it. Failures are never cached.
  Future<V> getOrLoad(K key, Future<V> Function() load) async {
    final hit = get(key);
    if (hit != null) return hit;
    final v = await load();
    put(key, v);
    return v;
  }

  void clear() => _entries.clear();
}

/// "At most once per [gap]" gate for refreshes triggered by app resume.
class ResumeThrottle {
  final Duration gap;
  final DateTime Function() _now;
  DateTime? _last;
  ResumeThrottle(
      {this.gap = const Duration(minutes: 1), DateTime Function()? now})
      : _now = now ?? DateTime.now;

  /// True when a refresh may run now (and records it).
  bool allow() {
    final n = _now();
    if (_last != null && n.difference(_last!) < gap) return false;
    _last = n;
    return true;
  }
}
