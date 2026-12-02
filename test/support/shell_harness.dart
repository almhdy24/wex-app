import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/design/palette.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/network/connectivity_service.dart';
import 'package:wex_app/core/network/swr_cache.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/core/widgets/wex_scaffold_shell.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/presentation/account_screen.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/catalog/presentation/catalog_screen.dart';
import 'package:wex_app/features/home/home_screen.dart';
import 'package:wex_app/features/orders/presentation/orders_screen.dart';
import 'package:wex_app/ui/skeleton.dart';

import 'harness.dart';

enum AppTab { home, store, orders, account }

const tabScreens = <AppTab, Type>{
  AppTab.home: HomeScreen,
  AppTab.store: CatalogScreen,
  AppTab.orders: OrdersScreen,
  AppTab.account: AccountScreen,
};

const _tabPaths = {
  AppTab.home: '/',
  AppTab.store: '/catalog',
  AppTab.orders: '/orders',
  AppTab.account: '/account',
};

/// How the scripted API behaves.
enum Api { never, serverError, notFound, offline, emptyOk, goodThenOffline }

const _kUser = User(id: 1, name: 'سارة', email: 'a@b.c', role: 'customer');

class _Repo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => AppConfig.defaults;
  @override
  Future<AppConfig> load() async => AppConfig.defaults;
}

Map<String, Object?> _item(int i) => {
      'id': i,
      'slug': 'hp-$i',
      'type': 'laptop',
      'name': 'HP Probook $i',
      'condition': 'new',
      'price_sdg': 1474400,
      'stock_status': 'in_stock',
    };

Object _ok(Object data, {Map<String, Object?>? meta}) => {
      'success': true,
      'message': '',
      'data': data,
      if (meta != null) 'meta': meta
    };

class Scripted {
  Api mode;
  Scripted(this.mode);
  int served = 0;

  Future<ResponseBody> handle(RequestOptions o, int n) {
    switch (mode) {
      case Api.never:
        return Completer<ResponseBody>().future;
      case Api.serverError:
        return Future.value(ScriptedAdapter.json(
            500, {'success': false, 'message': 'خطأ في الخادم'}));
      case Api.notFound:
        return Future.value(ScriptedAdapter.json(
            404, {'success': false, 'message': 'غير موجود'}));
      case Api.offline:
        return Future.error(DioException(
            requestOptions: o, type: DioExceptionType.connectionError));
      case Api.emptyOk:
        return Future.value(ScriptedAdapter.json(
            200,
            o.path.endsWith('/shop') || o.path.contains('/spec')
                ? _ok(<String, Object?>{})
                : _ok(<Object?>[], meta: {'total': 0, 'has_more': false})));
      case Api.goodThenOffline:
        served++;
        if (served > 40) {
          return Future.error(DioException(
              requestOptions: o, type: DioExceptionType.connectionError));
        }
        final p = o.path;
        if (p.contains('/products')) {
          return Future.value(ScriptedAdapter.json(
              200,
              _ok([_item(1), _item(2)],
                  meta: {'total': 2, 'has_more': false, 'next_cursor': null})));
        }
        if (p.endsWith('/orders')) {
          return Future.value(ScriptedAdapter.json(200, _ok(<Object?>[])));
        }
        return Future.value(ScriptedAdapter.json(200, _ok(<Object?>[])));
    }
  }
}

/// The REAL shell (tab bar + banner slot + the four real tab screens) with a scripted API,
/// the real connectivity wiring and a real GoRouter.
Future<GoRouter> pumpShell(
  WidgetTester t,
  AppTab tab, {
  required Api api,
  bool signedIn = false,
  Brightness brightness = Brightness.light,
  NetStatus? net,
  List<Override> extra = const [],
}) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final script = Scripted(api);
  final client = ApiClient(
    dio: Dio(BaseOptions(
        baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
      ..httpClientAdapter = ScriptedAdapter(script.handle),
    retryBackoff: const [],
    cache: SwrCache(),
  );
  final router = GoRouter(initialLocation: _tabPaths[tab]!, routes: [
    StatefulShellRoute.indexedStack(
      builder: (c, s, shell) => WexScaffoldShell(shell: shell),
      branches: [
        for (final p in _tabPaths.entries)
          StatefulShellBranch(routes: [
            GoRoute(
                path: p.value,
                builder: (c, s) => switch (p.key) {
                      AppTab.home => const HomeScreen(),
                      AppTab.store => const CatalogScreen(),
                      AppTab.orders => const OrdersScreen(),
                      AppTab.account => const AccountScreen(),
                    }),
          ]),
      ],
    ),
    GoRoute(
        path: '/login', builder: (c, s) => const Scaffold(body: Text('login'))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      serverTimeApiProvider.overrideWithValue(client),
      authControllerProvider.overrideWith((ref) => FakeAuth(
          AuthState(user: signedIn ? _kUser : null, bootstrapped: true))),
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      appConfigProvider.overrideWith((ref) => AppConfigController(_Repo())),
      apiProbeProvider.overrideWithValue(() async => true),
      if (net != null)
        connectivityProvider.overrideWith((ref) {
          final s = ConnectivityService(() async => false,
              hasNetwork: () async => net != NetStatus.offline,
              random: math.Random(1),
              observe: false);
          unawaited(s.check());
          return s;
        }),
      ...extra,
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: buildWexTheme(brightness: brightness),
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
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 400));
  return router;
}

/// The tab must show something: a visible non-empty text or a skeleton, in a body that has height.
void expectNotBlank(WidgetTester t, AppTab tab, {String? reason}) {
  final root = find.byType(tabScreens[tab]!);
  expect(root, findsOneWidget, reason: '${tab.name} screen is mounted');
  expect(t.getSize(root).height, greaterThan(200),
      reason: '${tab.name} has a body with height');
  final texts = find.descendant(of: root, matching: find.byType(RichText));
  final hasText = texts.evaluate().any((e) {
    final w = e.widget as RichText;
    return w.text.toPlainText().trim().isNotEmpty;
  });
  final hasSkeleton = find
      .descendant(of: root, matching: find.byType(SkeletonBox))
      .evaluate()
      .isNotEmpty;
  expect(hasText || hasSkeleton, isTrue,
      reason: reason ?? '${tab.name} shows a text or a skeleton, never blank');
}

/// WCAG contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Every visible text inside [tab] reaches 4.5:1 against the page bg or the card surface
/// (or is a label on a filled control, whose pair the palette test already covers).
List<String> lowContrastTexts(WidgetTester t, AppTab tab, WexPalette p) {
  final bad = <String>[];
  final root = find.byType(tabScreens[tab]!);
  for (final e in find
      .descendant(of: root, matching: find.byType(RichText))
      .evaluate()) {
    final w = e.widget as RichText;
    final s = w.text.toPlainText().trim();
    if (s.isEmpty || s.runes.first >= 0xE000 && s.runes.first <= 0xF8FF) {
      continue; // icon glyph: a UI component, 3:1 is enough
    }
    final c = w.text.style?.color;
    if (c == null) {
      bad.add('"$s": no colour');
      continue;
    }
    final best = math.max(contrast(c, p.bg), contrast(c, p.surface));
    final onFill =
        [p.onPrimary, p.onInverse, p.onAccent, p.onPrimarySoft].contains(c);
    if (best < 4.5 && !onFill) {
      bad.add('"$s": ${best.toStringAsFixed(2)}');
    }
  }
  return bad;
}
