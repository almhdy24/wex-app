import 'package:dio/dio.dart';

import '../../app/env.dart';
import 'api_envelope.dart';

/// Static fallback files the server writes next to the API (no PHP, no database):
/// `${origin}/snapshots/<name>.json`. Each is the exact JSON envelope of the matching endpoint
/// (`success`, `message`, `data`, `meta`) plus a top-level `snapshot: {generated_at, version: 1}`
/// outside `data`. Read only when the API itself failed (5xx or timeout).
///
///  - categories.json  = GET /categories
///  - brands.json      = GET /brands
///  - shop.json        = GET /shop
///  - products-top.json = GET /products?sort=newest&page=1 (first 12 items, default listing)
///  - home.json        = `data: {home_hero: [...], home_strip: [...]}`, the GET /promotions
///                       `data` per placement
class SnapshotReader {
  static const supportedVersion = 1;
  static const maxTopItems = 12;
  final Dio _dio;
  final String base;

  SnapshotReader({Dio? dio, String? base})
      : base = base ?? '${Env.origin}/snapshots',
        _dio = dio ??
            Dio(BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
                validateStatus: (_) => true,
                headers: {'Accept': 'application/json'}));

  /// Which file answers [path] + [query], or null when no snapshot covers it.
  static String? nameFor(String path, Map<String, Object?>? query) {
    switch (path) {
      case '/categories':
        return 'categories';
      case '/brands':
        return 'brands';
      case '/shop':
        return 'shop';
      case '/promotions':
        return query?['placement'] is String ? 'home' : null;
      case '/products':
        const allowed = {'sort', 'page', 'per_page'};
        final q = query ?? const {};
        if (q.keys.any((k) => !allowed.contains(k))) return null;
        if (q['sort'] != null && q['sort'] != 'newest') return null;
        if (q['page'] != null && '${q['page']}' != '1') return null;
        final n = int.tryParse('${q['per_page'] ?? maxTopItems}') ?? 0;
        return n >= 1 && n <= maxTopItems ? 'products-top' : null;
    }
    return null;
  }

  /// The snapshot answer for the request, with its generation time; null when none applies or
  /// the file is missing, malformed or of another version.
  Future<({ApiEnvelope envelope, DateTime generatedAt})?> read(
      String path, Map<String, Object?>? query) async {
    final name = nameFor(path, query);
    if (name == null) return null;
    try {
      final r = await _dio.get<Object?>('$base/$name.json');
      final j = r.data;
      if (r.statusCode != 200 || j is! Map || j['success'] != true) return null;
      final snap = j['snapshot'];
      if (snap is! Map || snap['version'] != supportedVersion) return null;
      final at = DateTime.tryParse('${snap['generated_at']}');
      if (at == null) return null;
      var data = j['data'];
      if (name == 'home') {
        data = data is Map ? data['${query!['placement']}'] : null;
        if (data == null) return null;
      }
      if (name == 'products-top' && data is List) {
        final n = int.tryParse('${query?['per_page'] ?? maxTopItems}')!;
        if (data.length > n) data = data.sublist(0, n);
      }
      return (
        envelope: ApiEnvelope(
            success: true,
            message: '${j['message'] ?? ''}',
            data: data,
            meta: j['meta'] is Map
                ? Map<String, dynamic>.from(j['meta'] as Map)
                : null),
        generatedAt: at.toUtc(),
      );
    } catch (_) {
      return null;
    }
  }
}
