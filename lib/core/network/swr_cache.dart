import 'dart:async';
import 'dart:convert';

import 'api_envelope.dart';
import 'swr_disk.dart';

/// Bump when a cached shape stops being readable by the models. A different value (or a different
/// app version) drops everything on disk at the next start.
const kDiskCacheFormat = 1;

/// One cached answer as served to the caller.
typedef SwrHit = ({ApiEnvelope value, bool fresh, DateTime fetchedAt});

/// Stale-while-revalidate store for the public catalogue GETs (home, product lists, product
/// details, shop, categories, brands, promotions). Memory first; when a [disk] is given the same
/// entries survive an app restart (home renders on a cold start without network).
///
///  - younger than [fresh]: served without touching the network;
///  - younger than [maxAge]: served at once and refreshed in the background, so the screen
///    shows content immediately even with a bad connection;
///  - older, or never loaded: the caller waits for the network, and only if that fails
///    [readOld] may still serve a copy up to [oldestUsable] old (flagged stale by the caller).
///
/// On disk: capped at [maxBytes] (20 MB) with least-recently-used eviction, at most [maxDetails]
/// product detail pages, a format/app-version key, and only public catalogue paths (see
/// [cacheable]); account, cart, orders and auth are never written.
class SwrCache {
  final Duration fresh;
  final Duration maxAge;
  final Duration oldestUsable;
  final int maxEntries;
  final int maxBytes;
  final int maxDetails;
  final String version;
  final SwrDisk? disk;
  final DateTime Function() _now;
  final _entries = <String, (DateTime, ApiEnvelope)>{};

  SwrCache(
      {this.fresh = const Duration(seconds: 30),
      this.maxAge = const Duration(hours: 24),
      this.oldestUsable = const Duration(days: 7),
      this.maxEntries = 80,
      this.maxBytes = 20 * 1024 * 1024,
      this.maxDetails = 30,
      this.version = 'v$kDiskCacheFormat',
      this.disk,
      DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static final _public = RegExp(
      r'^/(products(/[^/?]+)?(/facets)?|shop|categories|brands|promotions(/.*)?|shipping-zones)(\?.*)?$');
  static final _detail =
      RegExp(r'^[ag]\|/products/(?!facets|compare)[^/?|]+\|');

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

  /// Catalogue answers do not depend on who asks (per-user state lives on /user-state), so the
  /// disk copy is shared and always filed under the guest key.
  static String diskKey(String key) =>
      key.startsWith('a|') ? 'g|${key.substring(2)}' : key;

  SwrHit? read(String key) {
    final e = _entries[key];
    if (e == null) return null;
    final age = _now().difference(e.$1);
    if (age > maxAge || !_current(e.$1)) {
      _entries.remove(key);
      return null;
    }
    return (value: e.$2, fresh: age <= fresh, fetchedAt: e.$1);
  }

  /// Memory first, then disk (a disk hit is promoted to memory).
  Future<SwrHit?> lookup(String key) async {
    final m = read(key);
    if (m != null) return m;
    final d = await _fromDisk(key, maxAge);
    if (d == null || !_current(d.fetchedAt)) return null;
    _remember(key, d.fetchedAt, d.value);
    return (
      value: d.value,
      fresh: _now().difference(d.fetchedAt) <= fresh,
      fetchedAt: d.fetchedAt
    );
  }

  /// A copy older than [maxAge] (up to [oldestUsable]) for when the network failed.
  Future<({ApiEnvelope value, DateTime fetchedAt})?> readOld(String key) async {
    final e = _entries[key];
    if (e != null && _now().difference(e.$1) <= oldestUsable) {
      return (value: e.$2, fetchedAt: e.$1);
    }
    return _fromDisk(key, oldestUsable);
  }

  void _remember(String key, DateTime at, ApiEnvelope env) {
    _entries.remove(key);
    if (_entries.length >= maxEntries) _entries.remove(_entries.keys.first);
    _entries[key] = (at, env);
  }

  void write(String key, ApiEnvelope env) {
    final at = _now();
    _remember(key, at, env);
    final parts = key.split('|');
    if (disk != null && parts.length >= 2 && cacheable(parts[1])) {
      unawaited(_persist(diskKey(key), at, env));
    }
  }

  /// Pull-to-refresh: everything fetched before now must be asked from the network again.
  /// Saved copies stay on disk as the fallback for when that fails ([readOld]).
  void clear() {
    _entries.clear();
    _since = _now();
  }

  /// Forget everything, disk included (sign-out of a shared device, tests).
  Future<void> wipe() {
    _entries.clear();
    if (disk == null) return Future.value();
    return _chain(() async {
      _index = {};
      await disk!.wipe();
    });
  }

  DateTime? _since;
  bool _current(DateTime fetchedAt) =>
      _since == null || !fetchedAt.isBefore(_since!);

  // ---- disk ----------------------------------------------------------------------------

  static const _indexFile = 'index.json';

  /// key -> (file id, fetchedAt ms, last used ms, bytes). Null until loaded.
  Map<String, _Meta>? _index;
  Future<void> _tail = Future.value();

  /// Serialises every disk operation so index and files never interleave.
  Future<T> _chain<T>(Future<T> Function() op) {
    final done = _tail.then((_) => op());
    _tail = done.then((_) {}, onError: (Object _) {});
    return done;
  }

  Future<Map<String, _Meta>> _loadIndex() async {
    final cached = _index;
    if (cached != null) return cached;
    var idx = <String, _Meta>{};
    try {
      final raw = await disk!.read(_indexFile);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['v'] == version) {
          final entries = j['e'] as Map<String, dynamic>;
          idx = {
            for (final e in entries.entries)
              e.key: _Meta.fromJson(e.value as Map<String, dynamic>)
          };
        } else {
          await disk!.wipe(); // another app version or format: drop it all
        }
      }
    } catch (_) {
      idx = {};
      await disk!.wipe();
    }
    return _index = idx;
  }

  Future<void> _saveIndex() => disk!.write(
      _indexFile,
      jsonEncode({
        'v': version,
        'e': {for (final e in _index!.entries) e.key: e.value.toJson()}
      }));

  static String _id(String key) {
    // FNV-1a 64-bit as hex: a stable, file-safe name.
    var h = 0xcbf29ce484222325;
    for (final c in utf8.encode(key)) {
      h ^= c;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return h.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  Future<void> _persist(String key, DateTime at, ApiEnvelope env) =>
      _chain(() async {
        final idx = await _loadIndex();
        final body = jsonEncode(env.toJson());
        final id = _id(key);
        await disk!.write('$id.json', body);
        idx.remove(key);
        idx[key] = _Meta(id, at.millisecondsSinceEpoch,
            at.millisecondsSinceEpoch, utf8.encode(body).length);
        await _evict(keep: key);
        await _saveIndex();
      });

  /// Least recently used first until the byte cap and the detail cap hold.
  Future<void> _evict({required String keep}) async {
    final idx = _index!;
    Future<void> drop(String k) async {
      final m = idx.remove(k);
      if (m != null) await disk!.delete('${m.id}.json');
    }

    List<MapEntry<String, _Meta>> byUse(Iterable<String> keys) =>
        keys.where((k) => k != keep).map((k) => MapEntry(k, idx[k]!)).toList()
          ..sort((a, b) => a.value.used.compareTo(b.value.used));

    final details = idx.keys.where(_detail.hasMatch).toList();
    if (details.length > maxDetails) {
      final over = details.length - maxDetails;
      for (final e in byUse(details).take(over)) {
        await drop(e.key);
      }
    }
    var total = idx.values.fold<int>(0, (a, m) => a + m.bytes);
    if (total > maxBytes) {
      for (final e in byUse(idx.keys)) {
        if (total <= maxBytes) break;
        total -= e.value.bytes;
        await drop(e.key);
      }
    }
  }

  Future<({ApiEnvelope value, DateTime fetchedAt})?> _fromDisk(
      String key, Duration within) {
    if (disk == null) return Future.value(null);
    return _chain(() async {
      final idx = await _loadIndex();
      final k = diskKey(key);
      final m = idx[k];
      if (m == null) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(m.fetched, isUtc: true);
      if (_now().difference(at) > within) return null;
      try {
        final raw = await disk!.read('${m.id}.json');
        if (raw == null) {
          idx.remove(k);
          return null;
        }
        final env = ApiEnvelope.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map));
        idx[k] = m.touched(_now().millisecondsSinceEpoch);
        return (value: env, fetchedAt: at);
      } catch (_) {
        idx.remove(k);
        await disk!.delete('${m.id}.json');
        return null;
      }
    });
  }

  /// Entries currently indexed on disk (tests and diagnostics).
  Future<List<String>> diskKeys() =>
      _chain(() async => (await _loadIndex()).keys.toList());

  /// Resolves when every queued disk write is done.
  Future<void> flush() => _chain(() async {});
}

class _Meta {
  final String id;
  final int fetched;
  final int used;
  final int bytes;
  const _Meta(this.id, this.fetched, this.used, this.bytes);
  _Meta touched(int at) => _Meta(id, fetched, at, bytes);
  factory _Meta.fromJson(Map<String, dynamic> j) =>
      _Meta(j['i'] as String, j['f'] as int, j['u'] as int, j['b'] as int);
  Map<String, dynamic> toJson() =>
      {'i': id, 'f': fetched, 'u': used, 'b': bytes};
}
