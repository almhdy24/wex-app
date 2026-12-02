import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/design/palette.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/network/connectivity_service.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/features/app_gate/app_banner_slot.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/app_gate/banner_dismissals.dart';
import 'package:wex_app/l10n/tr.dart';
import 'package:wex_app/ui/app_banner.dart';
import 'package:wex_app/ui/icons.dart';

import 'support/harness.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Connectivity stand-in fixed at [at]; counts probes made by the banner's retry.
class _FixedNet extends ConnectivityService {
  int probes = 0;
  _FixedNet(NetState at)
      : super((() async => false),
            hasNetwork: () async => true, observe: false) {
    state = at;
  }
  @override
  Future<void> check() async => probes++;
}

class _FakeConfigRepo extends AppConfigRepository {
  final AppConfig cfg;
  _FakeConfigRepo(this.cfg);
  @override
  Future<AppConfig> cached() async => cfg;
  @override
  Future<AppConfig> load() async => cfg;
}

void main() {
  group('empty banner', () {
    for (final (title, body) in [
      (null, null),
      ('', ''),
      ('   ', null),
      (null, '  '),
    ]) {
      testWidgets('title=$title body=$body renders nothing, no X, no panel',
          (t) async {
        await pumpScreen(
          t,
          Scaffold(
            body: const SizedBox.shrink(),
            bottomNavigationBar:
                AppBanner(title: title, body: body, onClose: () {}),
          ),
        );
        expect(
            find.byType(Material).evaluate().where((e) {
              return e.findAncestorWidgetOfExactType<AppBanner>() != null;
            }),
            isEmpty);
        expect(find.byIcon(LucideIcons.x), findsNothing);
        expect(t.getSize(find.byType(AppBanner)).height, 0);
      });
    }

    testWidgets('a banner with a title renders with its X', (t) async {
      await pumpScreen(
        t,
        Scaffold(
          body: const SizedBox.shrink(),
          bottomNavigationBar: AppBanner(title: 'تنبيه', onClose: () {}),
        ),
      );
      expect(find.text('تنبيه'), findsOneWidget);
      expect(find.byIcon(LucideIcons.x), findsOneWidget);
    });
  });

  test('tone colours keep contrast >= 4.5 in light and dark', () {
    for (final p in [WexPalette.light, WexPalette.dark]) {
      for (final tone in BannerTone.values) {
        final (bg, fg) = bannerColors(p, tone);
        expect(_contrast(bg, fg), greaterThanOrEqualTo(4.5),
            reason: '${tone.name} dark=${p.isDark}');
      }
    }
  });

  group('pickBanner', () {
    const a = BannerSpec(
        id: 'a', tone: BannerTone.info, icon: LucideIcons.info, title: 'أ');
    const b = BannerSpec(
        id: 'b', tone: BannerTone.info, icon: LucideIcons.info, title: 'ب');
    const empty = BannerSpec(
        id: 'e', tone: BannerTone.info, icon: LucideIcons.info, title: ' ');
    test('one at a time, in priority order', () {
      expect(
          pickBanner(candidates: [a, b], isDismissed: (_) => false)!.id, 'a');
    });
    test('skips dismissed and empty candidates', () {
      expect(
          pickBanner(candidates: [empty, a, b], isDismissed: (i) => i == 'a')!
              .id,
          'b');
      expect(
          pickBanner(candidates: [empty], isDismissed: (_) => false), isNull);
      expect(pickBanner(candidates: [a], isDismissed: (_) => true), isNull);
    });
  });

  group('dismissals', () {
    test('persist by id and expire', () async {
      var now = DateTime(2026, 12, 1);
      final store = MemoryKeyValueStore();
      final d = BannerDismissals(store, now: () => now);
      await Future<void>.delayed(Duration.zero);
      expect(d.isDismissed('update-2.0.0'), isFalse);
      await d.dismiss('update-2.0.0', ttl: const Duration(days: 3));
      expect(d.isDismissed('update-2.0.0'), isTrue);
      expect(d.isDismissed('other'), isFalse);
      expect(jsonDecode(store.data[LocalKeys.bannerDismissals]!), isA<Map>());

      // A new session reads the same store.
      final again = BannerDismissals(store, now: () => now);
      await Future<void>.delayed(Duration.zero);
      expect(again.isDismissed('update-2.0.0'), isTrue);

      // After the expiry the banner may return.
      now = now.add(const Duration(days: 3, minutes: 1));
      expect(again.isDismissed('update-2.0.0'), isFalse);
    });
  });

  group('banner slot in the shell', () {
    Future<void> pumpSlot(WidgetTester t,
        {bool online = true,
        NetState? net,
        _FixedNet? holder,
        String latest = '1.0.0',
        required MemoryKeyValueStore store}) async {
      await pumpScreen(
        t,
        const Scaffold(
          body: SizedBox.expand(),
          bottomNavigationBar: Column(
              mainAxisSize: MainAxisSize.min,
              children: [AppBannerSlot(), SizedBox(height: 64)]),
        ),
        overrides: [
          keyValueStoreProvider.overrideWithValue(store),
          connectivityProvider.overrideWith((ref) =>
              holder ??
              _FixedNet(net ??
                  NetState(online ? NetStatus.online : NetStatus.offline))),
          appConfigProvider.overrideWith((ref) => AppConfigController(
              _FakeConfigRepo(AppConfig(latestVersion: latest)))),
        ],
      );
      await t.pump(const Duration(milliseconds: 50));
    }

    testWidgets('offline shows one banner without an X; update hidden',
        (t) async {
      await pumpSlot(t,
          online: false, latest: '99.0.0', store: MemoryKeyValueStore());
      expect(find.byType(AppBanner), findsOneWidget);
      expect(find.text(tr('net.offline')), findsOneWidget);
      expect(find.text('يتوفر إصدار أحدث من التطبيق'), findsNothing);
      expect(find.byIcon(LucideIcons.x), findsNothing);
    });

    testWidgets('limited network (API unreachable) says so, with a retry',
        (t) async {
      final net = _FixedNet(const NetState(NetStatus.limited));
      await pumpSlot(t, holder: net, store: MemoryKeyValueStore());
      expect(find.text(tr('net.limited')), findsOneWidget);
      expect(find.text(tr('net.offline')), findsNothing);
      await t.tap(find.text(Ar.offlineRetry));
      await t.pump();
      expect(net.probes, 1);
    });

    testWidgets('slow connection: the slow copy, nothing when fast', (t) async {
      await pumpSlot(t,
          net: const NetState(NetStatus.online, slow: true),
          store: MemoryKeyValueStore());
      expect(find.text(tr('net.slow')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await pumpSlot(t, online: true, store: MemoryKeyValueStore());
      expect(find.byType(AppBanner), findsNothing);
    });

    for (final (status, shown, hidden) in [
      (NetStatus.offline, 'net.offline', ['net.limited', 'net.serverBusy']),
      (NetStatus.limited, 'net.limited', ['net.offline', 'net.serverBusy']),
      (NetStatus.serverBusy, 'net.serverBusy', ['net.offline', 'net.limited']),
    ]) {
      testWidgets('$status with the slow flag up: one banner, priority wins',
          (t) async {
        await pumpSlot(t,
            net: NetState(status, slow: true), store: MemoryKeyValueStore());
        expect(find.byType(AppBanner), findsOneWidget);
        expect(find.text(tr(shown)), findsOneWidget);
        for (final h in [...hidden, 'net.slow']) {
          expect(find.text(tr(h)), findsNothing, reason: h);
        }
      });
    }

    testWidgets('server busy: its own copy and a retry, not a no-internet one',
        (t) async {
      final net = _FixedNet(const NetState(NetStatus.serverBusy));
      await pumpSlot(t, holder: net, store: MemoryKeyValueStore());
      expect(find.text('الخادم مشغول حاليًا. نعيد المحاولة تلقائيًا.'),
          findsOneWidget);
      await t.tap(find.text(Ar.offlineRetry));
      await t.pump();
      expect(net.probes, 1);
    });

    testWidgets('checking state shows no banner', (t) async {
      await pumpSlot(t,
          net: const NetState(NetStatus.checking),
          store: MemoryKeyValueStore());
      expect(find.byType(AppBanner), findsNothing);
    });

    testWidgets('a degraded connection never blocks the screen', (t) async {
      var taps = 0;
      await pumpScreen(
        t,
        Scaffold(
          body: Center(
              child: ElevatedButton(
                  onPressed: () => taps++,
                  child: const Text('cached content'))),
          bottomNavigationBar: const Column(
              mainAxisSize: MainAxisSize.min, children: [AppBannerSlot()]),
        ),
        overrides: [
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
          connectivityProvider.overrideWith(
              (ref) => _FixedNet(const NetState(NetStatus.offline))),
          appConfigProvider.overrideWith((ref) => AppConfigController(
              _FakeConfigRepo(const AppConfig(latestVersion: '1.0.0')))),
        ],
      );
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text(tr('net.offline')), findsOneWidget);
      expect(find.text('cached content'), findsOneWidget);
      await t.tap(find.text('cached content'));
      expect(taps, 1, reason: 'content stays usable under the banner');
    });

    testWidgets('update banner closes with X and stays closed (persisted)',
        (t) async {
      final store = MemoryKeyValueStore();
      await pumpSlot(t, online: true, latest: '99.0.0', store: store);
      expect(find.text('يتوفر إصدار أحدث من التطبيق'), findsOneWidget);
      await t.tap(find.byIcon(LucideIcons.x));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byType(AppBanner), findsNothing);
      expect(store.data[LocalKeys.bannerDismissals], contains('update-99.0.0'));

      // New session with the same store: still closed.
      await t.pumpWidget(const SizedBox());
      await pumpSlot(t, online: true, latest: '99.0.0', store: store);
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byType(AppBanner), findsNothing);
    });

    testWidgets('nothing to show: the slot takes no height', (t) async {
      await pumpSlot(t, online: true, store: MemoryKeyValueStore());
      expect(t.getSize(find.byType(AppBannerSlot)).height, 0);
    });
  });
}
