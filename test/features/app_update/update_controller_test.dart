import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/env.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/features/app_update/domain/in_app_update_service.dart';
import 'package:wex_app/features/app_update/domain/update_memory_store.dart';
import 'package:wex_app/features/app_update/domain/update_policy.dart';
import 'package:wex_app/features/app_update/presentation/update_controller.dart';

import 'fake_update_service.dart';

const _cfg14 = AppConfig(latestVersion: '1.4.0');

class _Rig {
  final FakeUpdateService service;
  final MemoryKeyValueStore kv;
  DateTime now;
  final opened = <String>[];
  bool openThrows = false;
  late UpdateController c;

  _Rig(
      {PlayUpdateInfo play = const PlayUpdateInfo(),
      MemoryKeyValueStore? kv,
      DateTime? now})
      : service = FakeUpdateService(play),
        kv = kv ?? MemoryKeyValueStore(),
        now = now ?? DateTime(2026, 12, 2) {
    c = newSession();
  }

  /// A fresh app start over the same store and clock.
  UpdateController newSession() => UpdateController(
        service: service,
        memory: UpdateMemoryStore(kv),
        now: () => now,
        open: (url) async {
          if (openThrows) throw StateError('no handler');
          opened.add(url);
        },
      );
}

void main() {
  test('optional update is offered, then not again in the same start',
      () async {
    final r = _Rig();
    await r.c.evaluate(_cfg14);
    expect(r.c.state.decision.kind, UpdateKind.optional);
    await r.c.markPrompted();
    await r.c.evaluate(_cfg14);
    expect(r.c.state.decision.kind, UpdateKind.none);
  });

  test('shown once per version: a new app start does not prompt again',
      () async {
    final r = _Rig();
    await r.c.evaluate(_cfg14);
    await r.c.markPrompted();
    final next = r.newSession();
    await next.evaluate(_cfg14);
    expect(next.state.decision.kind, UpdateKind.none);
    // A newer release is offered.
    await next.evaluate(const AppConfig(latestVersion: '1.5.0'));
    expect(next.state.decision.kind, UpdateKind.optional);
  });

  test('"later" snoozes for three days (persisted), then the prompt returns',
      () async {
    final r = _Rig();
    await r.c.evaluate(_cfg14);
    await r.c.snooze();
    final saved = await UpdateMemoryStore(r.kv).load();
    expect(saved.snoozedUntil, DateTime(2026, 12, 5));

    r.now = DateTime(2026, 12, 4, 23);
    final during = r.newSession();
    await during.evaluate(_cfg14);
    expect(during.state.decision.kind, UpdateKind.none);

    r.now = DateTime(2026, 12, 5, 0, 1);
    final after = r.newSession();
    await after.evaluate(_cfg14);
    expect(after.state.decision.kind, UpdateKind.optional);
  });

  test('accept with Play: flexible download starts; progress is shown',
      () async {
    final r = _Rig(play: playOffers);
    await r.c.evaluate(_cfg14);
    final d = await r.c.markPrompted();
    expect(d.route, UpdateRoute.flexible);
    expect(await r.c.accept(d), isTrue);
    expect(r.service.flexibleStarts, 1);
    expect(r.c.state.phase, UpdatePhase.downloading);

    r.service.events.add(const UpdateProgress(UpdateStage.downloading, 37));
    await Future<void>.delayed(Duration.zero);
    expect(r.c.state.percent, 37);

    r.service.events.add(const UpdateProgress(UpdateStage.downloaded));
    await Future<void>.delayed(Duration.zero);
    expect(r.c.state.phase, UpdatePhase.downloaded);

    expect(await r.c.restart(), isTrue);
    expect(r.service.completes, 1);
  });

  test('a failed or canceled download returns to idle', () async {
    final r = _Rig(play: playOffers);
    await r.c.evaluate(_cfg14);
    await r.c.accept(await r.c.markPrompted());
    r.service.events.add(const UpdateProgress(UpdateStage.failed));
    await Future<void>.delayed(Duration.zero);
    expect(r.c.state.phase, UpdatePhase.idle);
  });

  test('restart failure is reported, not thrown', () async {
    final r = _Rig();
    r.service.completeThrows = true;
    expect(await r.c.restart(), isFalse);
  });

  test('unsupported Play: accept opens the config store url', () async {
    final r = _Rig(play: PlayUpdateInfo.unsupported);
    await r.c.evaluate(const AppConfig(
        latestVersion: '1.4.0', storeUrl: 'https://play.example/app'));
    final d = await r.c.markPrompted();
    expect(d.route, UpdateRoute.store);
    expect(await r.c.accept(d), isTrue);
    expect(r.opened, ['https://play.example/app']);
    expect(r.service.flexibleStarts, 0);
  });

  test('no store link anywhere: the Play listing is opened', () async {
    final r = _Rig(play: PlayUpdateInfo.unsupported);
    await r.c.evaluate(_cfg14);
    await r.c.accept(await r.c.markPrompted());
    expect(r.opened, [Env.playListingUrl]);
  });

  test('user denies the Play dialog: nothing else opens', () async {
    final r = _Rig(play: playOffers);
    r.service.flexibleResult = UpdateStart.denied;
    await r.c.evaluate(_cfg14);
    expect(await r.c.accept(await r.c.markPrompted()), isTrue);
    expect(r.opened, isEmpty);
    expect(r.c.state.phase, UpdatePhase.idle);
  });

  test('flexible start fails: falls back to the store', () async {
    final r = _Rig(play: playOffers);
    r.service.flexibleResult = UpdateStart.failed;
    await r.c.evaluate(_cfg14);
    expect(await r.c.accept(await r.c.markPrompted()), isTrue);
    expect(r.opened, [Env.playListingUrl]);
  });

  group('resume and next start', () {
    test('a finished download is shown on the next app start', () async {
      final r = _Rig(play: const PlayUpdateInfo(downloaded: true));
      await r.c.evaluate(AppConfig.defaults);
      expect(r.c.state.phase, UpdatePhase.downloaded);
      expect(r.c.state.decision.kind, UpdateKind.none,
          reason: 'the restart banner replaces the sheet');
    });

    test(
        'download finished while backgrounded: resume shows the restart prompt',
        () async {
      final r = _Rig(play: playOffers);
      await r.c.evaluate(_cfg14);
      await r.c.accept(await r.c.markPrompted());
      r.service.info = const PlayUpdateInfo(downloaded: true);
      await r.c.onResume();
      expect(r.c.state.phase, UpdatePhase.downloaded);
    });

    test('an immediate update started earlier is resumed', () async {
      final r = _Rig(play: const PlayUpdateInfo(immediateInProgress: true));
      await r.c.evaluate(AppConfig.defaults);
      expect(r.service.immediateStarts, 1);
      await r.c.onResume();
      expect(r.service.immediateStarts, 2,
          reason: 'still in progress after the first one ended');
    });

    test('resume re-checks Play', () async {
      final r = _Rig();
      await r.c.evaluate(_cfg14);
      final before = r.service.checks;
      await r.c.onResume();
      expect(r.service.checks, before + 1);
    });
  });

  group('force gate button', () {
    test('immediate flow when Play allows it', () async {
      final r = _Rig(play: playOffers);
      expect(await r.c.startForce(), ForceResult.started);
      expect(r.service.immediateStarts, 1);
      expect(r.opened, isEmpty);
    });

    test('Play unsupported: opens the store once', () async {
      final r = _Rig(play: PlayUpdateInfo.unsupported);
      expect(await r.c.startForce(), ForceResult.storeOpened);
      expect(r.opened, [Env.playListingUrl]);
    });

    test('immediate flow failing falls back to the store', () async {
      final r = _Rig(play: playOffers);
      r.service.immediateResult = UpdateStart.failed;
      expect(await r.c.startForce(), ForceResult.storeOpened);
    });

    test('user cancels the Play screen: stays on the gate, store not opened',
        () async {
      final r = _Rig(play: playOffers);
      r.service.immediateResult = UpdateStart.denied;
      expect(await r.c.startForce(), ForceResult.denied);
      expect(r.opened, isEmpty);
    });

    test('store unreachable: failed, one attempt per tap (no loop)', () async {
      final r = _Rig(play: PlayUpdateInfo.unsupported);
      r.openThrows = true;
      expect(await r.c.startForce(), ForceResult.failed);
      expect(r.service.checks, 1);
    });
  });

  group('account check', () {
    test('up to date', () async {
      final r = _Rig(play: const PlayUpdateInfo());
      final res = await r.c.checkNow();
      expect(res.outcome, ManualCheck.upToDate);
    });

    test('update available: offers, even when snoozed or already shown',
        () async {
      final r = _Rig(play: playOffers);
      await r.c.evaluate(_cfg14);
      await r.c.snooze();
      final res = await r.c.checkNow();
      expect(res.outcome, ManualCheck.offer);
      expect(res.decision!.route, UpdateRoute.flexible);
    });

    test('unsupported: opens the store', () async {
      final r = _Rig(play: PlayUpdateInfo.unsupported);
      final res = await r.c.checkNow();
      expect(res.outcome, ManualCheck.storeOpened);
      expect(r.opened, [Env.playListingUrl]);
    });

    test('unsupported and the store cannot open: failed', () async {
      final r = _Rig(play: PlayUpdateInfo.unsupported);
      r.openThrows = true;
      expect((await r.c.checkNow()).outcome, ManualCheck.failed);
    });
  });
}
