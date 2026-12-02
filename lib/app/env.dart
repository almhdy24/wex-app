/// Compile-time config via --dart-define. No secrets live in the repo; every value below is
/// either public or supplied by CI.
///
///   --dart-define=API_BASE_URL=https://host/api/v1   (default: WEX_ORIGIN + /api/v1)
///   --dart-define=WEX_ORIGIN=https://host            (site origin for image paths; default production)
///   --dart-define=ENV=production|staging|dev
///   --dart-define=APP_VERSION=1.3.0                  (kept equal to pubspec by a test)
///   --dart-define=SHOW_AUTH_DEBUG=true               (closed testing only: failing path + status line)
///   --dart-define=STORE_URL=https://...              (update link when /app-config has none)
abstract final class Env {
  static const origin = String.fromEnvironment(
    'WEX_ORIGIN',
    defaultValue: 'https://wex-technology.com',
  );
  static const _apiBaseOverride = String.fromEnvironment('API_BASE_URL');

  /// Closed-testing diagnostics (failing path + status under the banner, Google/API error
  /// codes). `--dart-define=SHOW_AUTH_DEBUG=true`; off by default and in production builds.
  static const showAuthDebug = bool.fromEnvironment('SHOW_AUTH_DEBUG');
  static const name = String.fromEnvironment('ENV', defaultValue: 'production');
  static const appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.3.0');

  /// Build number (CI run number); empty in local builds.
  static const appBuild = String.fromEnvironment('APP_BUILD');
  static const storeUrl = String.fromEnvironment('STORE_URL');

  /// Last-resort target of the UPDATE flow only (the rating prompt keeps requiring a
  /// configured store_url: the listing may not be public yet during closed testing).
  static const playListingUrl =
      'https://play.google.com/store/apps/details?id=com.wextechnology.wex_app';

  static bool get isProduction => name == 'production';

  static String get apiBase => resolveApiBase(_apiBaseOverride, origin);

  /// An empty, blank or malformed `API_BASE_URL` (CI passes the repo variable even when it is
  /// unset, which arrives as an empty string) falls back to `<origin>/api/v1`.
  static String resolveApiBase(String override, String origin) {
    final o = override.trim();
    final uri = Uri.tryParse(o);
    final valid = uri != null &&
        uri.hasAuthority &&
        uri.host.isNotEmpty &&
        (uri.scheme == 'https' || uri.scheme == 'http');
    if (!valid) return '$origin/api/v1';
    return o.endsWith('/') ? o.substring(0, o.length - 1) : o;
  }

  /// Product/proof image paths from the API are relative → prefix with this.
  static String assetUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    final clean = path.startsWith('/') ? path.substring(1) : path;
    return '$origin/$clean';
  }
}
