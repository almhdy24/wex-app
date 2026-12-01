import 'api_envelope.dart';

/// Stale-while-revalidate store for the public catalogue GETs (home, product lists, product
/// details, shop, categories, brands, promotions). In memory, per app run.
///
///  - younger than [fresh]: served without touching the network;
///  - younger than [maxAge]: served at once and refreshed in the background, so the screen
///    shows content immediately even with a bad connection;
///  - older, or never loaded: the caller waits for the network.
class SwrCache {
  final Duration fresh;
  final Duration maxAge;
  final int maxEntries;
  final DateTime Function() _now;
  final _entries = <String, (DateTime, ApiEnvelope)>{};

  SwrCache(
      {this.fresh = const Duration(seconds: 30),
      this.maxAge = const Duration(hours: 24),
      this.maxEntries = 80,
      DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static final _public = RegExp(
      r'^/(products(/[^/?]+)?(/facets)?|shop|categories|brands|promotions(/.*)?|shipping-zones)(\?.*)?$');

  /// Only catalogue paths are cached: never account, cart, orders, auth or search history.
  /// Cursor pages are skipped (a cursor goes stale).
  static bool cacheable(String path) =>
      _public.hasMatch(path) && !path.contains('cursor=');

  String keyFor(String path, Map<String, Object?>? query,
      {required bool authed}) {
    final q = query == null || query.isEmpty
        ? ''
        : (query.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
            .map((e) => '${e.key}=${e.value}')
            .join('&');
    return '${authed ? 'a' : 'g'}|$path|$q';
  }

  ({ApiEnvelope value, bool fresh})? read(String key) {
    final e = _entries[key];
    if (e == null) return null;
    final age = _now().difference(e.$1);
    if (age > maxAge) {
      _entries.remove(key);
      return null;
    }
    return (value: e.$2, fresh: age <= fresh);
  }

  void write(String key, ApiEnvelope env) {
    _entries.remove(key);
    if (_entries.length >= maxEntries) _entries.remove(_entries.keys.first);
    _entries[key] = (_now(), env);
  }

  void clear() => _entries.clear();
}
