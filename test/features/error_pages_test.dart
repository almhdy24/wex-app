import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/app/router.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/errors/crash_reporter.dart';
import 'package:wex_app/l10n/tr.dart';

class _Recorder implements CrashReporter {
  final errors = <Object>[];
  @override
  void recordError(Object error, StackTrace? stack, {bool fatal = false}) =>
      errors.add(error);
}

/// The real redirect and error page over a stub home screen.
Future<GoRouter> _pump(WidgetTester t, String location,
    {_Recorder? reporter}) async {
  SharedPreferences.setMockInitialValues({});
  final router = buildAppRouter(
    initialLocation: location,
    routes: [GoRoute(path: '/', builder: (c, s) => const Text('HOME-STUB'))],
  );
  await t.pumpWidget(ProviderScope(
    overrides: [
      if (reporter != null) crashReporterProvider.overrideWithValue(reporter),
    ],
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
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
  ));
  await t.pumpAndSettle();
  return router;
}

/// Every string drawn by a Text widget on screen.
List<String> _texts(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.byType(Text)))
        w.data ?? w.textSpan?.toPlainText() ?? ''
    ];

void _noRawText(WidgetTester t) {
  final all = _texts(t).join('|');
  for (final bad in [
    'Exception',
    'GoException',
    'no routes',
    'Page Not Found',
    'Error',
    'error',
    'Null',
    'Instance of',
  ]) {
    expect(all, isNot(contains(bad)),
        reason: 'raw text "$bad" on screen: $all');
  }
  // Nothing in Latin letters at all: the page is Arabic only.
  expect(RegExp(r'[A-Za-z]{3,}').hasMatch(all.replaceAll('HOME-STUB', '')),
      isFalse,
      reason: all);
}

void main() {
  testWidgets('unknown route renders the friendly page, no exception text',
      (t) async {
    final rec = _Recorder();
    await _pump(t, '/no/such/page', reporter: rec);
    expect(find.text(tr('err.notFound.title')), findsOneWidget);
    expect(find.text(tr('err.notFound.body')), findsOneWidget);
    expect(find.text(tr('err.notFound.cta')), findsOneWidget);
    _noRawText(t);
    // The exception goes to the crash reporting hook, not to the screen.
    expect(rec.errors, isNotEmpty);
  });

  testWidgets('the button goes home', (t) async {
    await _pump(t, '/no/such/page');
    await t.tap(find.text(tr('err.notFound.cta')));
    await t.pumpAndSettle();
    expect(find.text('HOME-STUB'), findsOneWidget);
    expect(find.text(tr('err.notFound.title')), findsNothing);
  });

  for (final path in [
    '/admin/orders/X',
    '/admin',
    '/admin/',
    '/admin/users/1?tab=2',
  ]) {
    testWidgets('$path in the customer app goes home', (t) async {
      final router = await _pump(t, path);
      expect(find.text('HOME-STUB'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/');
      _noRawText(t);
    });
  }

  testWidgets('navigating to /admin/* later is redirected too', (t) async {
    final router = await _pump(t, '/');
    router.go('/admin/orders/X');
    await t.pumpAndSettle();
    expect(find.text('HOME-STUB'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/');
  });

  testWidgets('the page fits a 320x568 phone at 2.0 text scale', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(() {
      t.view.reset();
      t.platformDispatcher.clearAllTestValues();
    });
    await _pump(t, '/nope');
    expect(t.takeException(), isNull);
    expect(find.text(tr('err.notFound.cta')), findsOneWidget);
  });
}
