import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/design/palette.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/network/net_monitor.dart';
import 'package:wex_app/core/network/stale_data.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/app_gate/net_line.dart';
import 'package:wex_app/features/checkout/presentation/checkout_controller.dart';
import 'package:wex_app/l10n/tr.dart';

import 'support/harness.dart';
import 'support/net_fakes.dart';

class _Repo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => AppConfig.defaults;
  @override
  Future<AppConfig> load() async => AppConfig.defaults;
}

Shop _shop(String wa) => Shop(
    name: 'ويكس',
    address: '',
    phone: '',
    whatsapp: wa,
    workingHours: '',
    shopMapLink: '',
    lockHours: 4,
    appDiscountPercent: 0,
    ordersEnabled: true,
    ordersDisabledMessage: '',
    tickerEnabled: false);

final _now = DateTime(2026, 12, 3, 12);

Future<(FixedNet, List<String>)> _pump(WidgetTester t, NetIssue? issue,
    {bool back = false,
    DateTime? stale,
    String wa = '0912345678',
    Brightness brightness = Brightness.light}) async {
  final net = FixedNet(issue, backOnline: back);
  final opened = <String>[];
  await pumpScreen(
    t,
    Scaffold(
        body: Column(children: [NetLine(now: () => _now), const Text('body')])),
    brightness: brightness,
    overrides: [
      connectivityProvider.overrideWith((ref) => net),
      appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
      shopProvider.overrideWith((ref) async => _shop(wa)),
      staleSinceProvider
          .overrideWith((ref) => StaleSince()..served(stale ?? _now)),
      whatsAppOpenerProvider.overrideWithValue((n, {text}) async {
        opened.add(n);
      }),
    ],
  );
  await t.pump(const Duration(milliseconds: 100));
  return (net, opened);
}

const _keys = {
  NetIssue.slowNetwork: 'net.slow_network',
  NetIssue.slowServer: 'net.slow_server',
  NetIssue.noInternet: 'net.no_internet',
  NetIssue.deviceOffline: 'net.device_offline',
  NetIssue.serverDown: 'net.server_down',
  NetIssue.hostUnreachable: 'net.host_unreachable',
};

void main() {
  for (final issue in NetIssue.values) {
    for (final b in Brightness.values) {
      testWidgets('$issue ($b): one neutral line, message, retry, no red',
          (t) async {
        final (net, _) = await _pump(t, issue, brightness: b);
        expect(find.byKey(const Key('net-line')), findsOneWidget);
        expect(find.text(tr(_keys[issue]!)), findsOneWidget);
        // The other messages are not there: exactly one line.
        for (final k in _keys.entries.where((e) => e.key != issue)) {
          expect(find.text(tr(k.value)), findsNothing);
        }
        final p = b == Brightness.dark ? WexPalette.dark : WexPalette.light;
        final mat = t.widget<Material>(find.byKey(const Key('net-line')));
        expect(mat.color, p.surface2);
        final reds = {p.danger, p.dangerBg, p.dangerText};
        expect(reds.contains(mat.color), isFalse);
        for (final icon in t.widgetList<Icon>(find.descendant(
            of: find.byKey(const Key('net-line')),
            matching: find.byType(Icon)))) {
          expect(reds.contains(icon.color), isFalse);
        }
        for (final txt in t.widgetList<Text>(find.descendant(
            of: find.byKey(const Key('net-line')),
            matching: find.byType(Text)))) {
          expect(reds.contains(txt.style?.color), isFalse);
        }
        // Retry on every state.
        await t.tap(find.byKey(const Key('net-retry')));
        expect(net.retries, 1);
        expect(find.text(tr('net.retry')), findsOneWidget);
      });
    }
  }

  group('age chip', () {
    for (final issue in NetIssue.values) {
      final offline = issue == NetIssue.noInternet ||
          issue == NetIssue.deviceOffline ||
          issue == NetIssue.serverDown ||
          issue == NetIssue.hostUnreachable;
      testWidgets(
          '$issue with saved data: chip ${offline ? 'shown' : 'hidden'}',
          (t) async {
        await _pump(t, issue, stale: _now.subtract(const Duration(minutes: 5)));
        expect(find.byKey(const Key('net-age')),
            offline ? findsOneWidget : findsNothing);
        if (offline) {
          expect(find.text(Ar.lastUpdated(const Duration(minutes: 5))),
              findsOneWidget);
        }
      });
    }

    testWidgets('no saved data: no chip', (t) async {
      final net = FixedNet(NetIssue.noInternet);
      await pumpScreen(t, Scaffold(body: NetLine(now: () => _now)), overrides: [
        connectivityProvider.overrideWith((ref) => net),
        appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
        shopProvider.overrideWith((ref) async => _shop('')),
      ]);
      expect(find.byKey(const Key('net-age')), findsNothing);
    });
  });

  group('server_down extras', () {
    testWidgets('WhatsApp (shop number) and view saved', (t) async {
      final (_, opened) = await _pump(t, NetIssue.serverDown);
      expect(find.text(tr('net.whatsapp')), findsOneWidget);
      expect(find.text(tr('net.viewSaved')), findsOneWidget);
      await t.tap(find.byKey(const Key('net-whatsapp')));
      expect(opened, ['0912345678']);
      await t.tap(find.byKey(const Key('net-view-saved')));
      await t.pump();
      expect(find.byKey(const Key('net-line')), findsNothing,
          reason: 'view saved steps the line aside');
      expect(find.text('body'), findsOneWidget);
    });

    testWidgets(
        'hostUnreachable: suggests mobile data, keeps view saved and WhatsApp',
        (t) async {
      await _pump(t, NetIssue.hostUnreachable);
      expect(find.text(tr('net.host_unreachable')), findsOneWidget);
      expect(tr('net.host_unreachable'), contains('بيانات الهاتف'));
      expect(find.byKey(const Key('net-whatsapp')), findsOneWidget);
      expect(find.byKey(const Key('net-view-saved')), findsOneWidget);
    });

    testWidgets('no WhatsApp button without a number', (t) async {
      await _pump(t, NetIssue.serverDown, wa: '');
      expect(find.byKey(const Key('net-whatsapp')), findsNothing);
      expect(find.byKey(const Key('net-view-saved')), findsOneWidget);
    });

    for (final i in NetIssue.values.where(
        (i) => i != NetIssue.serverDown && i != NetIssue.hostUnreachable)) {
      testWidgets('$i has no extras', (t) async {
        await _pump(t, i);
        expect(find.byKey(const Key('net-whatsapp')), findsNothing);
        expect(find.byKey(const Key('net-view-saved')), findsNothing);
      });
    }
  });

  testWidgets('back online: a plain note, no retry', (t) async {
    await _pump(t, null, back: true);
    expect(find.text(tr('net.back_online')), findsOneWidget);
    expect(find.byKey(const Key('net-retry')), findsNothing);
  });

  testWidgets('nothing to say: no height', (t) async {
    await _pump(t, null);
    expect(t.getSize(find.byType(NetLine)).height, 0);
  });

  testWidgets('system text at 2x is capped for the line (no overflow, no wall)',
      (t) async {
    // The test font (Ahem) is far wider than real Arabic faces: use a roomy viewport.
    t.view.physicalSize = const Size(600, 1200);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(() {
      t.view.reset();
      t.platformDispatcher.clearAllTestValues();
    });
    await _pump(t, NetIssue.serverDown,
        stale: _now.subtract(const Duration(hours: 3)));
    final text = t.widget<Text>(find.byKey(const Key('net-line-text')));
    final scaler = MediaQuery.textScalerOf(
        t.element(find.byKey(const Key('net-line-text'))));
    expect(scaler.scale(10), closeTo(13, 0.001), reason: 'capped at 1.3x');
    expect(text.data, tr('net.server_down'));
    expect(t.takeException(), isNull);
  });
}
