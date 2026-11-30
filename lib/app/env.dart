/// Compile-time config via --dart-define. No secrets live in the repo; every value below is
/// either public or supplied by CI.
///
///   --dart-define=API_BASE_URL=https://host/api/v1   (default: WEX_ORIGIN + /api/v1)
///   --dart-define=WEX_ORIGIN=https://host            (site origin for image paths; default production)
///   --dart-define=ENV=production|staging|dev
///   --dart-define=APP_VERSION=1.2.0                  (kept equal to pubspec by a test)
///   --dart-define=STORE_URL=https://...              (update link when /app-config has none)
abstract final class Env {
  static const origin = String.fromEnvironment(
    'WEX_ORIGIN',
    defaultValue: 'https://wex-technology.com',
  );
  static const _apiBaseOverride = String.fromEnvironment('API_BASE_URL');
  static const name = String.fromEnvironment('ENV', defaultValue: 'production');
  static const appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.2.0');
  static const storeUrl = String.fromEnvironment('STORE_URL');

  static bool get isProduction => name == 'production';

  static String get apiBase =>
      _apiBaseOverride.isNotEmpty ? _apiBaseOverride : '$origin/api/v1';

  /// Product/proof image paths from the API are relative → prefix with this.
  static String assetUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    final clean = path.startsWith('/') ? path.substring(1) : path;
    return '$origin/$clean';
  }
}
