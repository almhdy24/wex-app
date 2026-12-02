import 'dart:async';

import 'package:wex_app/features/app_update/domain/in_app_update_service.dart';

/// Scripted Play: tests change [info] and push [events].
class FakeUpdateService implements InAppUpdateService {
  PlayUpdateInfo info;
  UpdateStart flexibleResult = UpdateStart.started;
  UpdateStart immediateResult = UpdateStart.started;
  bool completeThrows = false;

  /// When set, [checkForUpdate] waits for it (to act before the check ends).
  Completer<void>? gate;
  int checks = 0, flexibleStarts = 0, immediateStarts = 0, completes = 0;
  final events = StreamController<UpdateProgress>.broadcast();

  FakeUpdateService([this.info = const PlayUpdateInfo()]);

  @override
  Future<PlayUpdateInfo> checkForUpdate() async {
    checks++;
    await gate?.future;
    return info;
  }

  @override
  Stream<UpdateProgress> get progress => events.stream;

  @override
  Future<UpdateStart> startFlexible() async {
    flexibleStarts++;
    return flexibleResult;
  }

  @override
  Future<UpdateStart> startImmediate() async {
    immediateStarts++;
    return immediateResult;
  }

  @override
  Future<void> completeFlexible() async {
    completes++;
    if (completeThrows) throw StateError('no update downloaded');
  }
}

const playOffers = PlayUpdateInfo(
    available: true,
    versionCode: 42,
    flexibleAllowed: true,
    immediateAllowed: true);
