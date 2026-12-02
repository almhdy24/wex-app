import 'dart:async';

import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';

import '../domain/in_app_update_service.dart';

/// [InAppUpdateService] over the `in_app_update` plugin (Play Core app-update). The API only
/// works for builds installed from Google Play; everywhere else the plugin throws, which is
/// reported as "unsupported" so the caller uses the store link.
class PlayInAppUpdateService implements InAppUpdateService {
  const PlayInAppUpdateService();

  @override
  Future<PlayUpdateInfo> checkForUpdate() async {
    try {
      final i = await InAppUpdate.checkForUpdate();
      return PlayUpdateInfo(
        available: i.updateAvailability == UpdateAvailability.updateAvailable,
        versionCode: i.availableVersionCode ?? 0,
        immediateAllowed: i.immediateUpdateAllowed,
        flexibleAllowed: i.flexibleUpdateAllowed,
        stalenessDays: i.clientVersionStalenessDays ?? 0,
        priority: i.updatePriority,
        immediateInProgress: i.updateAvailability ==
            UpdateAvailability.developerTriggeredUpdateInProgress,
        downloaded: i.installStatus == InstallStatus.downloaded,
      );
    } catch (_) {
      // PlatformException (not a Play install), MissingPluginException, anything else.
      return PlayUpdateInfo.unsupported;
    }
  }

  /// The plugin reports the install status only, not bytes: [UpdateProgress.percent] is null.
  @override
  Stream<UpdateProgress> get progress =>
      InAppUpdate.installUpdateListener.handleError((Object _) {}).map((s) {
        switch (s) {
          case InstallStatus.downloaded:
            return const UpdateProgress(UpdateStage.downloaded);
          case InstallStatus.installing:
            return const UpdateProgress(UpdateStage.installing);
          case InstallStatus.installed:
            return const UpdateProgress(UpdateStage.installed);
          case InstallStatus.failed:
            return const UpdateProgress(UpdateStage.failed);
          case InstallStatus.canceled:
            return const UpdateProgress(UpdateStage.canceled);
          case InstallStatus.pending:
          case InstallStatus.downloading:
          case InstallStatus.unknown:
            return const UpdateProgress(UpdateStage.downloading);
        }
      });

  @override
  Future<UpdateStart> startFlexible() =>
      _start(InAppUpdate.startFlexibleUpdate);

  @override
  Future<UpdateStart> startImmediate() =>
      _start(InAppUpdate.performImmediateUpdate);

  Future<UpdateStart> _start(Future<AppUpdateResult> Function() run) async {
    try {
      switch (await run()) {
        case AppUpdateResult.success:
          return UpdateStart.started;
        case AppUpdateResult.userDeniedUpdate:
          return UpdateStart.denied;
        case AppUpdateResult.inAppUpdateFailed:
          return UpdateStart.failed;
      }
    } on PlatformException {
      return UpdateStart.failed;
    } catch (_) {
      return UpdateStart.failed;
    }
  }

  @override
  Future<void> completeFlexible() => InAppUpdate.completeFlexibleUpdate();
}
