import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/env.dart';
import '../../core/network/app_config.dart';
import '../app_update/domain/update_policy.dart';

class AppConfigState {
  final AppConfig config;

  /// False until the first load finished (or the 1.8 s launch budget ran out).
  final bool ready;
  const AppConfigState({this.config = AppConfig.defaults, this.ready = false});

  /// Installed version is below `min_supported_version`.
  bool get forceUpdate =>
      compareVersions(Env.appVersion, config.minSupportedVersion) < 0;

  bool get maintenance => config.maintenanceEnabled;

  /// Store page of the update flow: store_url, then the STORE_URL define, then the Play listing.
  String get updateUrl => resolveUpdateStoreUrl(config.storeUrl, Env.storeUrl);
}

/// Loads /app-config at launch without ever holding the app for more than [launchBudget].
class AppConfigController extends StateNotifier<AppConfigState> {
  final AppConfigRepository _repo;
  static const launchBudget = Duration(milliseconds: 1800);

  AppConfigController(this._repo) : super(const AppConfigState()) {
    unawaited(_launch());
  }

  Future<void> _launch() async {
    final cached = await _repo.cached();
    if (mounted) state = AppConfigState(config: cached);
    final fresh =
        await _repo.load().timeout(launchBudget, onTimeout: () => cached);
    if (mounted) state = AppConfigState(config: fresh, ready: true);
  }

  /// Re-fetch (app resumed, maintenance retry). Keeps the current config on failure.
  Future<void> refresh() async {
    final fresh = await _repo.load();
    if (mounted) state = AppConfigState(config: fresh, ready: true);
  }
}
