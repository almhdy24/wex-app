/// What Google Play says about this install. [supported] is false for sideloaded APKs,
/// non-Play installs, other platforms and any platform error: callers then fall back to the
/// store link.
class PlayUpdateInfo {
  final bool supported;
  final bool available;
  final int versionCode;
  final bool immediateAllowed;
  final bool flexibleAllowed;
  final int stalenessDays;
  final int priority;

  /// An immediate update started earlier is still running (resume it).
  final bool immediateInProgress;

  /// A flexible update finished downloading and waits for the restart.
  final bool downloaded;

  const PlayUpdateInfo({
    this.supported = true,
    this.available = false,
    this.versionCode = 0,
    this.immediateAllowed = false,
    this.flexibleAllowed = false,
    this.stalenessDays = 0,
    this.priority = 0,
    this.immediateInProgress = false,
    this.downloaded = false,
  });

  static const unsupported = PlayUpdateInfo(supported: false);
}

enum UpdateStage {
  downloading,
  downloaded,
  installing,
  installed,
  failed,
  canceled
}

/// A flexible-update event. [percent] is 0-100, or null when Play does not report it.
class UpdateProgress {
  final UpdateStage stage;
  final int? percent;
  const UpdateProgress(this.stage, [this.percent]);
}

enum UpdateStart { started, denied, failed }

/// The Play In-App Updates API behind a small seam (tests use a fake). Implementations never
/// throw from [checkForUpdate]: any failure is reported as [PlayUpdateInfo.unsupported].
abstract interface class InAppUpdateService {
  Future<PlayUpdateInfo> checkForUpdate();

  /// Events of a running flexible update (download progress, downloaded, failed...).
  Stream<UpdateProgress> get progress;

  /// Asks Play to download the update in the background (user consent dialog included).
  Future<UpdateStart> startFlexible();

  /// Installs the downloaded update and restarts the app.
  Future<void> completeFlexible();

  /// Full-screen Play flow; resolves when it ends (the app restarts on success).
  Future<UpdateStart> startImmediate();
}
