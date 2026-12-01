import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/env.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/presentation/account_screen.dart';
import 'package:wex_app/features/account/presentation/developer_credit.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/l10n/tr.dart';

import '../support/harness.dart';

class _ConfigRepo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => const AppConfig();
  @override
  Future<AppConfig> load() async => const AppConfig();
}

const _user = User(
    id: 1,
    name: 'م',
    email: 'm@example.com',
    role: 'customer',
    googleLinked: true);

List<Override> _overrides(List<String> opened, {bool signedIn = false}) => [
      externalLinkOpenerProvider.overrideWithValue((url) async {
        opened.add(url);
      }),
      shopProvider.overrideWith((ref) => Future<Shop>.error('no shop')),
      appConfigProvider
          .overrideWith((ref) => AppConfigController(_ConfigRepo())),
      authControllerProvider.overrideWith((ref) => FakeAuth(
          AuthState(bootstrapped: true, user: signedIn ? _user : null))),
    ];

/// Scrolls the Account list to its very end.
Future<void> _toEnd(WidgetTester t) async {
  final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
  for (var i = 0; i < 3; i++) {
    pos.jumpTo(pos.maxScrollExtent);
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  for (final signedIn in [false, true]) {
    group(signedIn ? 'signed in' : 'guest', () {
      testWidgets('the Account screen ends with the developer credit',
          (t) async {
        final opened = <String>[];
        await pumpScreen(t, const AccountScreen(),
            overrides: _overrides(opened, signedIn: signedIn));
        await t.pump(const Duration(milliseconds: 100));
        await _toEnd(t);
        expect(find.text(tr('about.dev.line')), findsOneWidget);
        // The old sentence is gone and the web tagline is not shown in the app.
        expect(find.text(tr('about.dev.tagline')), findsNothing);
        expect(find.textContaining('الكاشير'), findsNothing);

        // Below the version footer, and the last thing in the list.
        final version = find.text('ويكس تكنولوجي · الإصدار ${Env.appVersion}');
        expect(version, findsOneWidget);
        expect(t.getTopLeft(find.byType(DeveloperCredit)).dy,
            greaterThan(t.getBottomLeft(version).dy));
        final list = t.getRect(find.byType(ListView));
        expect(t.getRect(find.byType(DeveloperCredit)).bottom,
            lessThanOrEqualTo(list.bottom));
      });

      testWidgets('the button opens the request page, the logo the site',
          (t) async {
        final opened = <String>[];
        await pumpScreen(t, const AccountScreen(),
            overrides: _overrides(opened, signedIn: signedIn));
        await t.pump(const Duration(milliseconds: 100));
        await _toEnd(t);
        await t.tap(find.text(tr('about.dev.cta')));
        expect(opened, ['https://almhdy24.com/request/']);
        await t.tap(find.byKey(const ValueKey('dev-identity')));
        expect(opened.last, 'https://almhdy24.com/');
      });
    });
  }

  testWidgets('fits 360 wide at 200% text: two lines at most, 44 dp targets',
      (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(() {
      t.view.reset();
      t.platformDispatcher.clearAllTestValues();
    });
    await pumpScreen(
        t,
        const Scaffold(
            body: SingleChildScrollView(
                child: Padding(
                    padding: EdgeInsets.all(16), child: DeveloperCredit()))),
        overrides: _overrides([]));
    expect(t.takeException(), isNull);
    final line =
        t.renderObject<RenderParagraph>(find.text(tr('about.dev.line')));
    expect(line.didExceedMaxLines, isFalse);
    for (final f in [
      find.byKey(const ValueKey('dev-identity')),
      find.widgetWithText(InkWell, tr('about.dev.cta')),
    ]) {
      expect(t.getSize(f.first).height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('the logo has its semantics label', (t) async {
    final h = t.ensureSemantics();
    await pumpScreen(t, const Scaffold(body: DeveloperCredit()),
        overrides: _overrides([]));
    expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(tr('about.dev.logoAlt')))),
        findsWidgets);
    h.dispose();
  });
}
