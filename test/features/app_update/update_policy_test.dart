import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/env.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/app_update/domain/in_app_update_service.dart';
import 'package:wex_app/features/app_update/domain/update_memory_store.dart';
import 'package:wex_app/features/app_update/domain/update_policy.dart';
import 'package:wex_app/features/review/domain/review_prompt.dart';

final _now = DateTime(2026, 12, 2, 10);

UpdateDecision _decide({
  String installed = '1.3.0',
  String min = '1.0.0',
  String latest = '1.3.0',
  PlayUpdateInfo play = const PlayUpdateInfo(),
  UpdateMemory memory = const UpdateMemory(),
  DateTime? now,
  bool session = false,
  bool blocked = false,
}) =>
    decideUpdate(
      installed: installed,
      minSupported: min,
      latest: latest,
      play: play,
      memory: memory,
      now: now ?? _now,
      promptedThisSession: session,
      blocked: blocked,
    );

const _playOffers = PlayUpdateInfo(
    available: true,
    versionCode: 42,
    flexibleAllowed: true,
    immediateAllowed: true);

void main() {
  group('force', () {
    test('installed below min_supported: force, immediate when Play allows it',
        () {
      final d = _decide(min: '1.4.0', latest: '1.4.0', play: _playOffers);
      expect(d.kind, UpdateKind.force);
      expect(d.route, UpdateRoute.immediate);
    });

    test('force without Play (unsupported) goes to the store', () {
      final d = _decide(
          min: '1.4.0', latest: '1.4.0', play: PlayUpdateInfo.unsupported);
      expect(d.kind, UpdateKind.force);
      expect(d.route, UpdateRoute.store);
    });

    test('force when Play allows only flexible: the store', () {
      final d = _decide(
          min: '1.4.0',
          play: const PlayUpdateInfo(available: true, flexibleAllowed: true));
      expect(d.route, UpdateRoute.store);
    });

    test('force ignores snooze, session and blocked', () {
      final d = _decide(
        min: '1.4.0',
        memory: UpdateMemory(
            snoozedUntil: _now.add(const Duration(days: 1)),
            promptedKey: '1.4.0'),
        session: true,
        blocked: true,
      );
      expect(d.kind, UpdateKind.force);
    });

    test('exactly the minimum is not forced', () {
      expect(_decide(min: '1.3.0').kind, UpdateKind.none);
    });
  });

  group('optional', () {
    test('latest above installed: optional, store route without Play', () {
      final d = _decide(latest: '1.4.0', play: PlayUpdateInfo.unsupported);
      expect(d.kind, UpdateKind.optional);
      expect(d.route, UpdateRoute.store);
    });

    test('Play reports an update with an equal latest_version: flexible', () {
      final d = _decide(play: _playOffers);
      expect(d.kind, UpdateKind.optional);
      expect(d.route, UpdateRoute.flexible);
    });

    test('Play update but flexible not allowed: store', () {
      final d =
          _decide(play: const PlayUpdateInfo(available: true, versionCode: 5));
      expect(d.route, UpdateRoute.store);
    });

    test('nothing newer anywhere: none', () {
      expect(_decide().kind, UpdateKind.none);
    });

    test('unsupported Play never offers by itself', () {
      expect(_decide(play: PlayUpdateInfo.unsupported).kind, UpdateKind.none);
    });

    test('snoozed for three days: none until the snooze ends', () {
      final memory = UpdateMemory(snoozedUntil: _now.add(updateSnooze));
      expect(_decide(latest: '1.4.0', memory: memory).kind, UpdateKind.none);
      expect(
          _decide(
                  latest: '1.4.0',
                  memory: memory,
                  now: _now
                      .add(updateSnooze)
                      .subtract(const Duration(minutes: 1)))
              .kind,
          UpdateKind.none);
      expect(
          _decide(latest: '1.4.0', memory: memory, now: _now.add(updateSnooze))
              .kind,
          UpdateKind.optional);
    });

    test('the snooze is exactly three days', () {
      expect(updateSnooze, const Duration(days: 3));
    });

    test('shown once per release: the same one is not offered again', () {
      const memory = UpdateMemory(promptedKey: '1.4.0');
      expect(_decide(latest: '1.4.0', memory: memory).kind, UpdateKind.none);
      expect(
          _decide(latest: '1.5.0', memory: memory).kind, UpdateKind.optional);
    });

    test('Play releases are keyed by version code', () {
      const memory = UpdateMemory(promptedKey: 'code-42');
      expect(_decide(play: _playOffers, memory: memory).kind, UpdateKind.none);
      expect(
          _decide(
                  play: const PlayUpdateInfo(
                      available: true, versionCode: 43, flexibleAllowed: true),
                  memory: memory)
              .kind,
          UpdateKind.optional);
    });

    test('one prompt per app start', () {
      expect(_decide(latest: '1.4.0', session: true).kind, UpdateKind.none);
    });

    test('never while blocked (checkout, payment upload)', () {
      expect(_decide(latest: '1.4.0', blocked: true).kind, UpdateKind.none);
    });
  });

  group('strong', () {
    PlayUpdateInfo stale(int days, [int priority = 0]) => PlayUpdateInfo(
        available: true,
        versionCode: 42,
        flexibleAllowed: true,
        stalenessDays: days,
        priority: priority);

    test('13 days and priority 3 are still optional', () {
      expect(_decide(play: stale(13, 3)).kind, UpdateKind.optional);
    });

    test('staleness >= 14 days escalates', () {
      expect(_decide(play: stale(14)).kind, UpdateKind.strong);
    });

    test('priority >= 4 escalates', () {
      expect(_decide(play: stale(0, 4)).kind, UpdateKind.strong);
    });

    test('strong is offered again for the same release', () {
      const memory = UpdateMemory(promptedKey: 'code-42');
      expect(_decide(play: stale(20), memory: memory).kind, UpdateKind.strong);
    });

    test('strong still respects the snooze, the session and blocked', () {
      final snoozed = UpdateMemory(snoozedUntil: _now.add(updateSnooze));
      expect(_decide(play: stale(20), memory: snoozed).kind, UpdateKind.none);
      expect(_decide(play: stale(20), session: true).kind, UpdateKind.none);
      expect(_decide(play: stale(20), blocked: true).kind, UpdateKind.none);
    });
  });

  group('store link', () {
    test('config store_url > STORE_URL define > Play listing', () {
      expect(
          resolveUpdateStoreUrl('https://cfg', 'https://env'), 'https://cfg');
      expect(resolveUpdateStoreUrl('', 'https://env'), 'https://env');
      expect(resolveUpdateStoreUrl('  ', ''), Env.playListingUrl);
      expect(Env.playListingUrl,
          'https://play.google.com/store/apps/details?id=com.wextechnology.wex_app');
    });
  });

  group('store link wiring', () {
    test('AppConfigState.updateUrl: config first, Play listing last', () {
      expect(
          const AppConfigState(config: AppConfig(storeUrl: 'https://cfg'))
              .updateUrl,
          'https://cfg');
      expect(const AppConfigState().updateUrl, Env.playListingUrl);
    });

    test('the rating prompt does NOT use the Play listing fallback', () {
      expect(reviewLink(configUrl: '', buildUrl: ''), isNull);
    });
  });

  group('prompt location', () {
    test('only the home screen', () {
      expect(updatePromptAllowedAt('/'), isTrue);
      expect(updatePromptAllowedAt('/checkout'), isFalse);
      expect(updatePromptAllowedAt('/orders/WX-1'), isFalse);
      expect(updatePromptAllowedAt('/cart'), isFalse);
      expect(updatePromptAllowedAt('/login'), isFalse);
    });
  });

  group('memory store', () {
    test('round trip and corrupt value', () async {
      final kv = MemoryKeyValueStore();
      final store = UpdateMemoryStore(kv);
      expect((await store.load()).promptedKey, isNull);
      await store.save(UpdateMemory(
          snoozedUntil: DateTime.fromMillisecondsSinceEpoch(5000),
          promptedKey: '1.4.0'));
      final m = await store.load();
      expect(m.snoozedUntil, DateTime.fromMillisecondsSinceEpoch(5000));
      expect(m.promptedKey, '1.4.0');
      await kv.write(LocalKeys.updatePrompt, '{broken');
      expect((await store.load()).snoozedUntil, isNull);
    });
  });
}
