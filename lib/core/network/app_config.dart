import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/env.dart';
import '../../data/models/shop.dart';
import '../errors/failure.dart';
import '../format/store_status.dart';
import '../logging/app_log.dart';
import 'happy_connect.dart';
import 'net_config.dart';
import 'request_meta.dart';

/// One trust-strip entry from `/app-config` `trust_points` (title + short line, optional icon key).
class TrustPoint {
  final String title;
  final String body;
  final String icon;

  /// Policy page the point opens: a key of `policy_urls` (returns | terms | delivery ...), or ''.
  final String target;
  const TrustPoint(this.title, this.body, this.icon, [this.target = '']);
}

/// Typed, defensive view of GET /app-config. Every field has a safe default so a missing or
/// malformed config never breaks the app.
class AppConfig {
  final String minSupportedVersion;
  final String latestVersion;
  final bool maintenanceEnabled;
  final String maintenanceMessage;
  final Map<int, DayHours?>? storeHours;
  final String whatsappNumber;
  final int priceLockHours;
  final Map<String, bool> featureFlags;
  final String storeUrl;

  /// `policy_urls`: privacy, terms, returns. Paths (`/terms`) or full https URLs.
  final Map<String, String> policyUrls;

  /// `trust_points`: empty when the server does not send them (the home strip is then hidden).
  final List<TrustPoint> trustPoints;

  /// `network`: thresholds and probe list of the network-state logic (defaults when absent).
  final NetConfig net;

  /// True when parsed from a server response (live or cached), false for built-in defaults.
  final bool loaded;

  const AppConfig({
    this.minSupportedVersion = '1.0.0',
    this.latestVersion = '1.0.0',
    this.maintenanceEnabled = false,
    this.maintenanceMessage = defaultMaintenance,
    this.storeHours,
    this.whatsappNumber = '',
    this.priceLockHours = 4,
    this.featureFlags = const {},
    this.storeUrl = '',
    this.policyUrls = const {},
    this.trustPoints = const [],
    this.net = NetConfig.defaults,
    this.loaded = false,
  });

  static const defaultMaintenance = 'المتجر في صيانة قصيرة. نعود قريبًا.';
  static const defaults = AppConfig();

  /// Policy link for [kind] (privacy | terms | returns), the server's value or its default path.
  String policyUrl(String kind) =>
      policyUrls[kind] ?? _defaultPolicyPaths[kind] ?? '';

  /// Flags default to ON when the server did not send them (never hide a feature by accident).
  bool flag(String name) => featureFlags[name] ?? true;

  factory AppConfig.fromJson(Map<String, Object?> j) {
    final m = j['maintenance'] is Map
        ? Map<String, Object?>.from(j['maintenance'] as Map)
        : const <String, Object?>{};
    final flags = <String, bool>{};
    if (j['feature_flags'] is Map) {
      (j['feature_flags'] as Map).forEach((k, v) {
        if (v is bool) flags[k.toString()] = v;
      });
    }
    final msg = (m['message_ar'] ?? '').toString().trim();
    final lock = j['price_lock_hours'];
    return AppConfig(
      minSupportedVersion: _ver(j['min_supported_version'], '1.0.0'),
      latestVersion: _ver(j['latest_version'], '1.0.0'),
      maintenanceEnabled: m['enabled'] == true,
      maintenanceMessage: msg.isEmpty ? defaultMaintenance : msg,
      storeHours: _hours(j['store_hours']),
      whatsappNumber: (j['whatsapp_number'] ?? '').toString(),
      priceLockHours: lock is num && lock >= 1 ? lock.round() : 4,
      featureFlags: flags,
      storeUrl: (j['store_url'] ?? '').toString(),
      policyUrls: {
        if (j['policy_urls'] is Map)
          for (final e in (j['policy_urls'] as Map).entries)
            if (e.value is String && (e.value as String).trim().isNotEmpty)
              e.key.toString(): (e.value as String).trim()
      },
      trustPoints: _trust(j['trust_points']),
      net: NetConfig.fromJson(j['network']),
      loaded: true,
    );
  }

  static List<TrustPoint> _trust(Object? raw) {
    if (raw is! List) return const [];
    final out = <TrustPoint>[];
    for (final e in raw) {
      if (e is! Map || e['active'] == false) continue;
      final title = (e['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      out.add(TrustPoint(
          title,
          (e['sub'] ?? '').toString().trim(),
          (e['icon'] ?? '').toString().trim(),
          (e['target'] ?? '').toString().trim()));
    }
    return out.take(3).toList();
  }

  static String _ver(Object? v, String fallback) =>
      v is String && RegExp(r'^\d+\.\d+\.\d+$').hasMatch(v.trim())
          ? v.trim()
          : fallback;

  static Map<int, DayHours?>? _hours(Object? raw) => parseStoreHours(raw);
}

const _defaultPolicyPaths = {
  'privacy': '/privacy-policy',
  'terms': '/terms',
  'returns': '/returns',
  'delivery': '/delivery',
};

/// Compares dotted versions numerically: negative when [a] < [b].
int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      [for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

/// Loads /app-config with an on-disk cache and ETag revalidation.
/// [load] never throws and never waits longer than [budget] for the network.
class AppConfigRepository {
  static const _kBody = 'wex_app_config_body';
  static const _kEtag = 'wex_app_config_etag';
  final Dio _dio;
  final Future<SharedPreferences> Function() _prefs;
  final Duration budget;

  AppConfigRepository({
    Dio? dio,
    Future<SharedPreferences> Function()? prefs,
    this.budget = const Duration(seconds: 2),
  })  : _dio = dio ??
            (Dio(BaseOptions(
              baseUrl: Env.apiBase,
              headers: {
                'Accept': 'application/json',
                'Accept-Language': 'ar',
                'X-Client': 'native',
              },
              validateStatus: (_) => true,
            ))
              ..httpClientAdapter = wexHttpAdapter()
              ..interceptors.add(const RequestMetaInterceptor())),
        _prefs = prefs ?? SharedPreferences.getInstance;

  /// Cached config (or defaults), without touching the network.
  Future<AppConfig> cached() async {
    try {
      final raw = (await _prefs()).getString(_kBody);
      if (raw == null) return AppConfig.defaults;
      return AppConfig.fromJson(
          Map<String, Object?>.from(jsonDecode(raw) as Map));
    } catch (e) {
      AppLog.w('app-config cache unreadable', e);
      return AppConfig.defaults;
    }
  }

  /// Fresh config within [budget]; otherwise the cached one, otherwise defaults.
  Future<AppConfig> load() async {
    final cachedCfg = await cached();
    try {
      final prefs = await _prefs();
      final etag = prefs.getString(_kEtag);
      final resp = await _dio
          .get<Object?>('/app-config',
              options: Options(
                headers: {if (etag != null) 'If-None-Match': etag},
                sendTimeout: budget,
                receiveTimeout: budget,
              ))
          .timeout(budget);
      if (resp.statusCode == 304) return cachedCfg;
      final body = resp.data;
      if (resp.statusCode == 200 && body is Map && body['data'] is Map) {
        final data = Map<String, Object?>.from(body['data'] as Map);
        await prefs.setString(_kBody, jsonEncode(data));
        final tag = resp.headers.value('etag');
        if (tag != null) await prefs.setString(_kEtag, tag);
        return AppConfig.fromJson(data);
      }
      final f = failureFromResponse(resp.statusCode, body);
      AppLog.w('app-config failed: $f');
    } catch (e) {
      AppLog.w('app-config unavailable, using cache/defaults', e);
    }
    return cachedCfg;
  }
}
