import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../app/providers.dart';
import '../../../core/network/app_config.dart';
import '../../../core/storage/storage_providers.dart';
import '../../account/presentation/developer_credit.dart'
    show externalLinkOpenerProvider;
import '../../app_gate/app_config_controller.dart';
import '../data/play_update_service.dart';
import '../domain/in_app_update_service.dart';
import '../domain/update_memory_store.dart';
import '../domain/update_policy.dart';

enum UpdatePhase { idle, downloading, downloaded }

class UpdateState {
  /// A prompt (sheet) is due: [UpdateKind.optional] or [UpdateKind.strong]. Force is the gate.
  final UpdateDecision decision;
  final UpdatePhase phase;

  /// 0-100 while downloading, null when Play does not report it.
  final int? percent;
  const UpdateState({
    this.decision = UpdateDecision.none,
    this.phase = UpdatePhase.idle,
    this.percent,
  });

  UpdateState copyWith(
          {UpdateDecision? decision, UpdatePhase? phase, int? percent}) =>
      UpdateState(
        decision: decision ?? this.decision,
        phase: phase ?? this.phase,
        percent: phase != null && phase != UpdatePhase.downloading
            ? null
            : (percent ?? this.percent),
      );
}

/// Result of the Account "check for updates" tap.
enum ManualCheck { upToDate, offer, storeOpened, failed }

class ManualCheckResult {
  final ManualCheck outcome;
  final UpdateDecision? decision;
  const ManualCheckResult(this.outcome, [this.decision]);
}

/// Result of the gate's "update now" tap.
enum ForceResult { started, denied, storeOpened, failed }

/// Runs the update policy against Play and /app-config and drives the flexible / immediate
/// flows. Never throws to callers: every platform failure degrades to the store link.
class UpdateController extends StateNotifier<UpdateState> {
  final InAppUpdateService _service;
  final UpdateMemoryStore _memory;
  final DateTime Function() _now;
  final Future<void> Function(String url) _open;
  final String _installed;
  AppConfig _cfg = AppConfig.defaults;
  bool _promptedThisSession = false;
  bool _checking = false;
  bool _immediateRunning = false;
  StreamSubscription<UpdateProgress>? _sub;

  UpdateController({
    required InAppUpdateService service,
    required UpdateMemoryStore memory,
    required DateTime Function() now,
    required Future<void> Function(String url) open,
    String installed = Env.appVersion,
  })  : _service = service,
        _memory = memory,
        _now = now,
        _open = open,
        _installed = installed,
        super(const UpdateState()) {
    _sub = _service.progress.listen(_onProgress, onError: (Object _) {});
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  String get storeUrl => resolveUpdateStoreUrl(_cfg.storeUrl, Env.storeUrl);

  void _onProgress(UpdateProgress p) {
    if (!mounted) return;
    switch (p.stage) {
      case UpdateStage.downloading:
        state =
            state.copyWith(phase: UpdatePhase.downloading, percent: p.percent);
      case UpdateStage.downloaded:
        state = state.copyWith(phase: UpdatePhase.downloaded);
      case UpdateStage.installing:
      case UpdateStage.installed:
      case UpdateStage.failed:
      case UpdateStage.canceled:
        state = state.copyWith(phase: UpdatePhase.idle);
    }
  }

  /// App start (config ready), resume and config refresh. Safe to call repeatedly.
  Future<void> evaluate(AppConfig cfg) async {
    _cfg = cfg;
    if (_checking) return;
    _checking = true;
    try {
      final play = await _service.checkForUpdate();
      if (!mounted) return;
      if (play.downloaded) {
        state = state.copyWith(phase: UpdatePhase.downloaded);
      }
      if (play.immediateInProgress && !_immediateRunning) {
        unawaited(_resumeImmediate());
      }
      final memory = await _memory.load();
      if (!mounted) return;
      var d = decideUpdate(
        installed: _installed,
        minSupported: cfg.minSupportedVersion,
        latest: cfg.latestVersion,
        play: play,
        memory: memory,
        now: _now(),
        promptedThisSession: _promptedThisSession,
      );
      // The gate owns force; a download in progress or waiting for restart owns the banner.
      if (d.kind == UpdateKind.force || state.phase != UpdatePhase.idle) {
        d = UpdateDecision.none;
      }
      state =
          UpdateState(decision: d, phase: state.phase, percent: state.percent);
    } finally {
      _checking = false;
    }
  }

  Future<void> onResume() => evaluate(_cfg);

  Future<void> _resumeImmediate() async {
    _immediateRunning = true;
    try {
      await _service.startImmediate();
    } finally {
      _immediateRunning = false;
    }
  }

  /// The sheet is about to show: one prompt per app start, once per release.
  Future<UpdateDecision> markPrompted() async {
    final d = state.decision;
    _promptedThisSession = true;
    state = state.copyWith(decision: UpdateDecision.none);
    final m = await _memory.load();
    await _memory.save(UpdateMemory(
        snoozedUntil: m.snoozedUntil,
        promptedKey: d.targetKey.isEmpty ? m.promptedKey : d.targetKey));
    return d;
  }

  /// "لاحقًا": no prompt for three days.
  Future<void> snooze() async {
    _promptedThisSession = true;
    state = state.copyWith(decision: UpdateDecision.none);
    final m = await _memory.load();
    await _memory.save(UpdateMemory(
        snoozedUntil: _now().add(updateSnooze), promptedKey: m.promptedKey));
  }

  /// "حدّث الآن" on the sheet: flexible download when Play allows it, else the store.
  /// Returns false when nothing could be started or opened.
  Future<bool> accept(UpdateDecision d) async {
    if (d.route == UpdateRoute.flexible) {
      final r = await _service.startFlexible();
      if (r == UpdateStart.started) {
        if (mounted && state.phase == UpdatePhase.idle) {
          state = state.copyWith(phase: UpdatePhase.downloading);
        }
        return true;
      }
      if (r == UpdateStart.denied) return true;
    }
    return _openStore();
  }

  /// "أعد التشغيل للتثبيت".
  Future<bool> restart() async {
    try {
      await _service.completeFlexible();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The gate's button: immediate flow when Play allows it, otherwise the store.
  Future<ForceResult> startForce() async {
    final play = await _service.checkForUpdate();
    if (play.supported && play.available && play.immediateAllowed) {
      final r = await _service.startImmediate();
      if (r == UpdateStart.started) return ForceResult.started;
      if (r == UpdateStart.denied) return ForceResult.denied;
    }
    return await _openStore() ? ForceResult.storeOpened : ForceResult.failed;
  }

  /// Account screen: a user-asked check, ignoring snooze and the once-per-release rule.
  Future<ManualCheckResult> checkNow() async {
    final play = await _service.checkForUpdate();
    if (!play.supported) {
      return ManualCheckResult(
          await _openStore() ? ManualCheck.storeOpened : ManualCheck.failed);
    }
    if (play.downloaded && mounted) {
      state = state.copyWith(phase: UpdatePhase.downloaded);
      return const ManualCheckResult(ManualCheck.offer, UpdateDecision.none);
    }
    final d = decideUpdate(
      installed: _installed,
      minSupported: _cfg.minSupportedVersion,
      latest: _cfg.latestVersion,
      play: play,
      memory: const UpdateMemory(),
      now: _now(),
    );
    if (d.kind == UpdateKind.none) {
      return const ManualCheckResult(ManualCheck.upToDate);
    }
    return ManualCheckResult(ManualCheck.offer, d);
  }

  Future<bool> _openStore() async {
    try {
      await _open(storeUrl);
      return true;
    } catch (_) {
      return false;
    }
  }
}

final inAppUpdateServiceProvider =
    Provider<InAppUpdateService>((ref) => const PlayInAppUpdateService());

/// Test seam: the clock behind the snooze.
final updateClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

final updateControllerProvider =
    StateNotifierProvider<UpdateController, UpdateState>((ref) {
  final c = UpdateController(
    service: ref.read(inAppUpdateServiceProvider),
    memory: UpdateMemoryStore(ref.read(keyValueStoreProvider)),
    now: ref.read(updateClockProvider),
    open: ref.read(externalLinkOpenerProvider),
  );
  ref.listen<AppConfigState>(appConfigProvider, (_, s) {
    if (s.ready) unawaited(c.evaluate(s.config));
  }, fireImmediately: true);
  return c;
});
