import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/network/connectivity_service.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/features/account/presentation/developer_credit.dart';
import 'package:wex_app/features/app_gate/app_banner_slot.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/app_gate/app_gate.dart';
import 'package:wex_app/features/app_update/domain/in_app_update_service.dart';
import 'package:wex_app/features/app_update/domain/update_memory_store.dart';
import 'package:wex_app/features/app_update/domain/update_policy.dart';
import 'package:wex_app/features/app_update/presentation/update_controller.dart';
import 'package:wex_app/features/app_update/presentation/update_prompt_host.dart';
import 'package:wex_app/features/app_update/presentation/version_check_tile.dart';
import 'package:wex_app/ui/app_banner.dart';

import '../../support/harness.dart';
import 'fake_update_service.dart';

class _ConfigRepo extends AppConfigRepository {
  final AppConfig cfg;
  _ConfigRepo(this.cfg);
  @override
  Future<AppConfig> cached() async => cfg;
  @override
  Future<AppConfig> load() async => cfg;
}

class _Net extends ConnectivityService {
  _Net()
      : super((() async => false),
            hasNetwork: () async => true, observe: false) {
    state = const NetState(NetStatus.online);
  }
}

class _Rig {
  final FakeUpdateService service;
  final MemoryKeyValueStore kv = MemoryKeyValueStore();
  final opened = <String>[];
  DateTime now = DateTime(2026, 12, 2);
  final AppConfig cfg;
  _Rig(PlayUpdateInfo play,
      {this.cfg = const AppConfig(latestVersion: '1.4.0')})
      : service = FakeUpdateService(play);

  List<Override> get overrides => [
        inAppUpdateServiceProvider.overrideWithValue(service),
        keyValueStoreProvider.overrideWithValue(kv),
        updateClockProvider.overrideWithValue(() => now),
        externalLinkOpenerProvider.overrideWithValue((u) async {
          opened.add(u);
        }),
        connectivityProvider.overrideWith((ref) => _Net()),
        appConfigProvider
            .overrideWith((ref) => AppConfigController(_ConfigRepo(cfg))),
      ];
}

/// Home stand-in: host + banner slot, plus a /checkout route to push.
Future<GoRouter> _pumpHome(WidgetTester t, _Rig r) async {
  late GoRouter router;
  await pumpScreen(
    t,
    Builder(builder: (context) {
      router = GoRouter.of(context);
      return const Scaffold(
        body: Stack(children: [Text('home'), UpdatePromptHost()]),
        bottomNavigationBar: AppBannerSlot(),
      );
    }),
    overrides: r.overrides,
    routes: [
      GoRoute(
          path: '/checkout',
          builder: (c, s) => const Scaffold(body: Text('checkout'))),
    ],
  );
  await t.pump(const Duration(milliseconds: 200));
  await t.pump(const Duration(milliseconds: 400));
  return router;
}

void main() {
  group('sheet', () {
    testWidgets('shows once with the Fusha copy', (t) async {
      final r = _Rig(playOffers);
      await _pumpHome(t, r);
      expect(find.text('تحديث جديد متاح'), findsOneWidget);
      expect(find.text('حدّث الآن'), findsOneWidget);
      expect(find.text('لاحقًا'), findsOneWidget);
      expect(find.byKey(const Key('update-sheet-body')), findsOneWidget);
    });

    testWidgets('"لاحقًا" persists a three-day snooze', (t) async {
      final r = _Rig(playOffers);
      await _pumpHome(t, r);
      await t.tap(find.text('لاحقًا'));
      await t.pumpAndSettle();
      expect(find.text('تحديث جديد متاح'), findsNothing);
      final m = await UpdateMemoryStore(r.kv).load();
      expect(m.snoozedUntil, DateTime(2026, 12, 5));
      expect(r.service.flexibleStarts, 0);
    });

    testWidgets(
        '"حدّث الآن" starts the flexible flow and the banner shows progress',
        (t) async {
      final r = _Rig(playOffers);
      await _pumpHome(t, r);
      await t.tap(find.text('حدّث الآن'));
      await _settle(t);
      expect(r.service.flexibleStarts, 1);
      expect(find.text('جارٍ تنزيل التحديث…'), findsOneWidget);

      r.service.events.add(const UpdateProgress(UpdateStage.downloading, 42));
      await t.pump();
      await t.pump();
      expect(find.text('جارٍ تنزيل التحديث… 42٪'), findsOneWidget);
      final bar = t.widget<LinearProgressIndicator>(
          find.byKey(const Key('banner-progress')));
      expect(bar.value, closeTo(0.42, 1e-9));
    });

    testWidgets('downloaded: restart button calls completeFlexible', (t) async {
      final r = _Rig(playOffers);
      await _pumpHome(t, r);
      await t.tap(find.text('حدّث الآن'));
      await _settle(t);
      r.service.events.add(const UpdateProgress(UpdateStage.downloaded));
      await t.pump();
      await t.pump();
      expect(find.text('اكتمل التنزيل'), findsOneWidget);
      expect(find.byType(AppBanner), findsOneWidget);
      await t.tap(find.text('أعد التشغيل للتثبيت'));
      await t.pump();
      expect(r.service.completes, 1);
    });

    testWidgets('a finished download is offered again on the next start',
        (t) async {
      final r =
          _Rig(const PlayUpdateInfo(downloaded: true), cfg: AppConfig.defaults);
      await _pumpHome(t, r);
      expect(find.text('اكتمل التنزيل'), findsOneWidget);
      expect(find.text('أعد التشغيل للتثبيت'), findsOneWidget);
    });

    testWidgets('no Play: the sheet opens the store link', (t) async {
      final r = _Rig(PlayUpdateInfo.unsupported);
      await _pumpHome(t, r);
      await t.tap(find.text('حدّث الآن'));
      await _settle(t);
      expect(r.opened, [
        'https://play.google.com/store/apps/details?id=com.wextechnology.wex_app'
      ]);
    });

    testWidgets('strong prompt uses the stronger wording', (t) async {
      final r = _Rig(const PlayUpdateInfo(
          available: true,
          versionCode: 9,
          flexibleAllowed: true,
          stalenessDays: 20));
      await _pumpHome(t, r);
      expect(find.text(Ar.updateSheetBodyStrong), findsOneWidget);
    });

    testWidgets('never prompts while checkout is open; shows after leaving it',
        (t) async {
      final r = _Rig(playOffers);
      r.service.gate = Completer<void>();
      late GoRouter router;
      await pumpScreen(
        t,
        Builder(builder: (context) {
          router = GoRouter.of(context);
          return const Scaffold(
              body: Stack(children: [Text('home'), UpdatePromptHost()]));
        }),
        overrides: r.overrides,
        routes: [
          GoRoute(
              path: '/checkout',
              builder: (c, s) => const Scaffold(body: Text('checkout'))),
        ],
      );
      // Open checkout before the update check finishes.
      unawaitedPush(router);
      await t.pump(const Duration(milliseconds: 100));
      r.service.gate!.complete();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('checkout'), findsOneWidget);
      expect(find.text('تحديث جديد متاح'), findsNothing);
      expect(r.service.flexibleStarts, 0);

      router.pop();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('تحديث جديد متاح'), findsOneWidget);
    });

    testWidgets('snoozed start: no sheet', (t) async {
      final r = _Rig(playOffers);
      await UpdateMemoryStore(r.kv)
          .save(UpdateMemory(snoozedUntil: DateTime(2026, 12, 4)));
      await _pumpHome(t, r);
      expect(find.text('تحديث جديد متاح'), findsNothing);
    });
  });

  group('gate', () {
    Future<void> pumpGate(WidgetTester t, _Rig r) async {
      await pumpScreen(t, const AppGate(child: Text('app')),
          overrides: r.overrides);
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('force update: immediate flow, no dismiss', (t) async {
      final r = _Rig(playOffers,
          cfg: const AppConfig(
              minSupportedVersion: '9.0.0', latestVersion: '9.0.0'));
      await pumpGate(t, r);
      expect(find.text('يلزم تحديث التطبيق'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('لاحقًا'), findsNothing);
      await t.tap(find.text('حدّث الآن'));
      await t.pump();
      await t.pump();
      expect(r.service.immediateStarts, 1);
      expect(r.opened, isEmpty);
    });

    testWidgets('force update without Play: opens the store', (t) async {
      final r = _Rig(PlayUpdateInfo.unsupported,
          cfg: const AppConfig(
              minSupportedVersion: '9.0.0',
              latestVersion: '9.0.0',
              storeUrl: 'https://play.example/x'));
      await pumpGate(t, r);
      await t.tap(find.text('حدّث الآن'));
      await t.pump();
      await t.pump();
      expect(r.opened, ['https://play.example/x']);
      expect(r.service.immediateStarts, 0);
    });

    testWidgets('store unreachable: error with retry, one attempt per tap',
        (t) async {
      final r = _Rig(PlayUpdateInfo.unsupported,
          cfg: const AppConfig(
              minSupportedVersion: '9.0.0', latestVersion: '9.0.0'));
      var attempts = 0;
      final overrides = [
        ...r.overrides,
        externalLinkOpenerProvider.overrideWithValue((u) async {
          attempts++;
          throw StateError('no handler');
        }),
      ];
      await pumpScreen(t, const AppGate(child: Text('app')),
          overrides: overrides);
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('حدّث الآن'));
      await t.pump();
      await t.pump();
      expect(find.textContaining(Ar.updateFailed), findsOneWidget);
      expect(find.text(Ar.maintenanceRetry), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(attempts, 1, reason: 'no automatic loop');
      await t.tap(find.text(Ar.maintenanceRetry));
      await t.pump();
      await t.pump();
      expect(attempts, 2);
    });

    testWidgets('resume re-checks Play (immediate update in progress resumes)',
        (t) async {
      final r = _Rig(const PlayUpdateInfo(), cfg: AppConfig.defaults);
      await pumpGate(t, r);
      final before = r.service.checks;
      r.service.info = const PlayUpdateInfo(immediateInProgress: true);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await t.pump();
      expect(r.service.checks, greaterThan(before));
      expect(r.service.immediateStarts, 1);
    });
  });

  group('account version line', () {
    Future<void> pumpTile(WidgetTester t, _Rig r) async {
      await pumpScreen(
          t, const Scaffold(body: Center(child: VersionCheckTile())),
          overrides: r.overrides);
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('shows the version and the check label', (t) async {
      await pumpTile(t, _Rig(const PlayUpdateInfo(), cfg: AppConfig.defaults));
      expect(find.textContaining('الإصدار'), findsOneWidget);
      expect(find.text('التحقق من التحديثات'), findsOneWidget);
    });

    testWidgets('up to date: a visible result', (t) async {
      final r = _Rig(const PlayUpdateInfo(), cfg: AppConfig.defaults);
      await pumpTile(t, r);
      await t.tap(find.byKey(const Key('version-check')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('تطبيقك على أحدث إصدار'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('update available: opens the update sheet', (t) async {
      final r = _Rig(playOffers, cfg: AppConfig.defaults);
      await pumpTile(t, r);
      await t.tap(find.byKey(const Key('version-check')));
      await t.pumpAndSettle();
      expect(find.text('تحديث جديد متاح'), findsOneWidget);
    });

    testWidgets('unsupported: opens the store', (t) async {
      final r = _Rig(PlayUpdateInfo.unsupported, cfg: AppConfig.defaults);
      await pumpTile(t, r);
      await t.tap(find.byKey(const Key('version-check')));
      await t.pump();
      await t.pump();
      expect(r.opened, hasLength(1));
      expect(r.opened.single, contains('play.google.com'));
    });
  });
}

/// pumpAndSettle never ends while the indeterminate progress bar spins.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void unawaitedPush(GoRouter r) {
  r.push<void>('/checkout');
}
