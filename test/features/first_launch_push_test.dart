import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/app/router.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/data/repositories/push_repository.dart';
import 'package:wex_app/features/push/first_launch_prompt.dart';
import 'package:wex_app/features/push/push_service.dart';

class _FakePush extends PushService {
  bool asked;
  final bool granted;
  int requests = 0;
  int marks = 0;
  _FakePush({this.asked = false, this.granted = false})
      : super(PushRepository(ApiClient()));
  @override
  Future<bool> alreadyAsked() async => asked;
  @override
  Future<bool> permissionGranted() async => granted;
  @override
  Future<void> markAsked() async {
    marks++;
    asked = true;
  }

  @override
  Future<bool> requestPermission() async {
    requests++;
    asked = true;
    return true;
  }
}

const _enable = 'تفعيل الإشعارات';
const _notNow = 'ليس الآن';

Future<void> _pump(WidgetTester t, _FakePush push) async {
  SharedPreferences.setMockInitialValues({});
  final router = GoRouter(navigatorKey: rootNavigatorKey, routes: [
    GoRoute(
        path: '/',
        builder: (c, s) => const Scaffold(
            body: Stack(children: [Text('HOME'), FirstLaunchPushPrompt()]))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [pushServiceProvider.overrideWithValue(push)],
    child: MaterialApp.router(
      routerConfig: router,
      theme: buildWexTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
  ));
}

void main() {
  setUp(FirstLaunchPushPrompt.resetForTest);

  testWidgets('first launch: the sheet appears after the delay, not before',
      (t) async {
    final push = _FakePush();
    await _pump(t, push);
    await t.pump(const Duration(milliseconds: 1000));
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text(_enable), findsNothing,
        reason: 'never blocks first render');
    await t.pump(const Duration(milliseconds: 2000));
    await t.pumpAndSettle();
    expect(find.text(_notNow), findsOneWidget);
  });

  testWidgets('"not now" is remembered and the app never asks again',
      (t) async {
    final push = _FakePush();
    await _pump(t, push);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await t.tap(find.text(_notNow));
    await t.pumpAndSettle();
    expect(push.marks, 1);
    expect(push.asked, isTrue);
    expect(push.requests, 0, reason: 'no system dialog after "not now"');

    // Same launch (a rebuilt shell) and a later launch: no sheet either way.
    await t.pumpWidget(const SizedBox());
    await _pump(t, push);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text(_notNow), findsNothing);
    FirstLaunchPushPrompt.resetForTest(); // a new process
    await t.pumpWidget(const SizedBox());
    await _pump(t, push);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text(_notNow), findsNothing);
    expect(push.requests, 0);
  });

  testWidgets('"enable" asks the system once', (t) async {
    final push = _FakePush();
    await _pump(t, push);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await t.tap(find.text(_enable).last);
    await t.pumpAndSettle();
    expect(push.requests, 1);
  });

  testWidgets('already answered earlier: never shown', (t) async {
    final push = _FakePush(asked: true);
    await _pump(t, push);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text(_notNow), findsNothing);
    expect(push.requests, 0);
  });

  testWidgets('already granted: never shown', (t) async {
    final push = _FakePush(granted: true);
    await _pump(t, push);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text(_notNow), findsNothing);
    expect(push.requests, 0);
  });
}
