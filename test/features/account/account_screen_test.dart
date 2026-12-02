import 'dart:math' as math;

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
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/presentation/account_screen.dart';
import 'package:wex_app/features/account/presentation/developer_credit.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/policies/data/policy_repository.dart';

import 'package:wex_app/ui/icons.dart';

import '../../support/harness.dart';

AppConfig _config = const AppConfig();

/// What `/pages/overrides` answers (null = unknown / offline).
Set<String>? _active;

class _ConfigRepo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => _config;
  @override
  Future<AppConfig> load() async => _config;
}

const _user = User(
    id: 1,
    name: 'منى',
    email: 'mona@example.com',
    role: 'customer',
    googleLinked: true);

class RecordingAuth extends FakeAuth {
  RecordingAuth([super.s]);
  int logouts = 0;
  @override
  Future<void> logout() async {
    logouts++;
    state = const AuthState(bootstrapped: true);
  }
}

List<Override> overrides({
  bool signedIn = false,
  List<String>? opened,
  RecordingAuth? auth,
}) =>
    [
      externalLinkOpenerProvider.overrideWithValue((url) async {
        opened?.add(url);
      }),
      shopProvider.overrideWith((ref) => Future<Shop>.error('no shop')),
      activePagesProvider.overrideWith((ref) async => _active),
      appConfigProvider
          .overrideWith((ref) => AppConfigController(_ConfigRepo())),
      authControllerProvider.overrideWith((ref) =>
          auth ??
          RecordingAuth(
              AuthState(bootstrapped: true, user: signedIn ? _user : null))),
    ];

Future<void> pumpAccount(WidgetTester t,
    {bool signedIn = false,
    List<String>? opened,
    RecordingAuth? auth,
    Map<String, Object> prefs = const {}}) async {
  await pumpScreen(t, const AccountScreen(),
      overrides: overrides(signedIn: signedIn, opened: opened, auth: auth),
      prefs: prefs);
  await t.pump(const Duration(milliseconds: 100));
}

Future<void> scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
}

void main() {
  themeTests();
  rowTests();
  headerTests();
  loggedInTests();
  policyRowTests();
  group('data saver', () {
    testWidgets('the Account screen has the switch, off by default', (t) async {
      await pumpAccount(t);
      await scrollTo(t, find.byKey(const Key('data-saver-switch')));
      expect(find.text('توفير البيانات'), findsOneWidget);
      expect(
          t
              .widget<SwitchListTile>(
                  find.byKey(const Key('data-saver-switch')))
              .value,
          isFalse);
    });
  });

  group('area 1: activity section', () {
    testWidgets('the section is called نشاطي and holds the three rows',
        (t) async {
      await pumpAccount(t, signedIn: true);
      expect(find.text('نشاطي'), findsOneWidget);
      // 'طلباتي' is now only the row, not also the section title.
      expect(find.text('طلباتي'), findsOneWidget);
      expect(find.text('المفضلة'), findsOneWidget);
      expect(find.text('الإشعارات'), findsOneWidget);
    });

    testWidgets('guests keep orders and favorites but not notifications',
        (t) async {
      await pumpAccount(t);
      expect(find.text('نشاطي'), findsOneWidget);
      expect(find.text('طلباتي'), findsOneWidget);
      expect(find.text('المفضلة'), findsOneWidget);
      expect(find.text('الإشعارات'), findsNothing);
      expect(find.text('إعدادات الإشعارات'), findsNothing);
    });
  });
}

void themeTests() {
  group('area 2: theme segmented control', () {
    Finder seg(String mode) => find.byKey(ValueKey('theme-$mode'));

    testWidgets('three equal full-width 44 dp segments, system selected',
        (t) async {
      await pumpAccount(t);
      await scrollTo(t, find.text('المظهر'));
      final bar = find.byKey(const ValueKey('theme-segmented'));
      expect(bar, findsOneWidget);
      expect(t.getSize(bar).height, 44);
      final list = t.getRect(find.byType(ListView));
      // full width of the content column (16 dp padding each side)
      expect(t.getSize(bar).width, list.width - 32);
      final w = [
        for (final m in ['system', 'light', 'dark']) t.getSize(seg(m)).width
      ];
      expect(w[0], closeTo(w[1], 0.5));
      expect(w[1], closeTo(w[2], 0.5));
      for (final m in ['system', 'light', 'dark']) {
        expect(t.getSize(seg(m)).height, 44);
      }
      expect(find.text('حسب النظام'), findsOneWidget);
      expect(find.text('فاتح'), findsOneWidget);
      expect(find.text('داكن'), findsOneWidget);
    });

    Color? fill(WidgetTester t, String mode) {
      final box = t.widget<DecoratedBox>(find
          .descendant(of: seg(mode), matching: find.byType(DecoratedBox))
          .first);
      return (box.decoration as BoxDecoration).color;
    }

    testWidgets(
        'selected segment is navy with white text; tap applies and persists',
        (t) async {
      await pumpAccount(t);
      await scrollTo(t, find.text('المظهر'));
      final primary = Theme.of(t.element(find.byType(AccountScreen)))
          .extension<WexPalette>()!
          .primary;
      expect(fill(t, 'system'), primary);
      expect(fill(t, 'dark'), isNot(primary));
      final label = t.widget<Text>(find.text('حسب النظام'));
      expect(label.style!.color, const Color(0xFFFFFFFF));

      await t.tap(seg('dark'));
      await t.pumpAndSettle();
      expect(fill(t, 'dark'), primary);
      expect(fill(t, 'system'), isNot(primary));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('wex_theme_mode'), 'dark');
    });

    testWidgets('a saved choice is restored', (t) async {
      await pumpAccount(t, prefs: {'wex_theme_mode': 'light'});
      await t.pumpAndSettle();
      await scrollTo(t, find.text('المظهر'));
      final primary = Theme.of(t.element(find.byType(AccountScreen)))
          .extension<WexPalette>()!
          .primary;
      expect(fill(t, 'light'), primary);
    });
  });
}

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void rowTests() {
  group('area 3: rows and section labels', () {
    testWidgets('rows are 64 dp with a 40 dp icon container', (t) async {
      await pumpAccount(t, signedIn: true);
      for (final label in ['طلباتي', 'المفضلة', 'الإشعارات']) {
        final row =
            find.ancestor(of: find.text(label), matching: find.byType(InkWell));
        expect(t.getSize(row.first).height, 64, reason: label);
      }
      final icons = find.byKey(const ValueKey('row-icon'));
      expect(icons, findsWidgets);
      for (final e in icons.evaluate()) {
        expect(t.getSize(find.byWidget(e.widget)), const Size(40, 40));
      }
    });

    testWidgets('the chevron sits on the end side (left in RTL)', (t) async {
      await pumpAccount(t, signedIn: true);
      final row = find
          .ancestor(of: find.text('طلباتي'), matching: find.byType(InkWell))
          .first;
      final chevron = find.descendant(
          of: row, matching: find.byIcon(LucideIcons.chevronLeft));
      expect(chevron, findsOneWidget);
      expect(
          find.descendant(
              of: row, matching: find.byIcon(LucideIcons.chevronRight)),
          findsNothing);
      expect(t.getCenter(chevron).dx,
          lessThan(t.getCenter(find.text('طلباتي')).dx));
    });

    for (final b in [Brightness.light, Brightness.dark]) {
      testWidgets('section labels: 14 sp semibold, contrast >= 4.5 ($b)',
          (t) async {
        await pumpScreen(t, const AccountScreen(),
            overrides: overrides(), brightness: b);
        await t.pump(const Duration(milliseconds: 100));
        final style = t.widget<Text>(find.text('نشاطي')).style!;
        expect(style.fontSize, 14);
        expect(style.fontWeight, FontWeight.w600);
        final p = Theme.of(t.element(find.byType(AccountScreen)))
            .extension<WexPalette>()!;
        expect(_contrast(style.color!, p.bg), greaterThanOrEqualTo(4.5));
      });
    }
  });
}

void headerTests() {
  group('area 4: sticky header', () {
    testWidgets('solid, no divider at the top; divider once scrolled',
        (t) async {
      await pumpAccount(t);
      const divider = ValueKey('header-divider');
      expect(find.text('حسابي'), findsOneWidget);
      expect(find.byKey(divider), findsNothing);

      // The header is opaque and the list starts below it (never behind the title).
      final bar = find.ancestor(
          of: find.text('حسابي'), matching: find.byType(Material));
      final m = t.widget<Material>(bar.first);
      expect(m.color!.a, 1.0);
      expect(t.getTopLeft(find.byType(ListView)).dy,
          greaterThanOrEqualTo(t.getBottomLeft(find.text('حسابي')).dy));

      await t.drag(find.byType(ListView), const Offset(0, -150));
      await t.pumpAndSettle();
      expect(find.byKey(divider), findsOneWidget);
      expect(t.getSize(find.byKey(divider)).height, 1);

      await t.drag(find.byType(ListView), const Offset(0, 400));
      await t.pumpAndSettle();
      expect(find.byKey(divider), findsNothing);
    });
  });
}

/// Like [pumpAccount] but with the routes the rows push to; they render a marker text.
Future<GoRouter> pumpRouted(WidgetTester t,
    {bool signedIn = false, RecordingAuth? auth, List<String>? opened}) async {
  SharedPreferences.setMockInitialValues({});
  Widget marker(String name) => Scaffold(body: Text('route:$name'));
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (c, s) => const AccountScreen()),
    for (final r in [
      '/account/delete',
      '/login',
      '/orders',
      '/wishlist',
      '/policy/terms',
      '/policy/privacy',
      '/policy/returns',
      '/policy/faq',
      '/policy/delivery',
      '/policy/contact',
      '/policy/about',
    ])
      GoRoute(path: r, builder: (c, s) => marker(r)),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: overrides(signedIn: signedIn, auth: auth, opened: opened),
    child: MaterialApp.router(
      routerConfig: router,
      theme: buildWexTheme(brightness: Brightness.light),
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
  await t.pump(const Duration(milliseconds: 150));
  return router;
}

void loggedInTests() {
  group('area 6: logged-in account', () {
    testWidgets('profile row shows name and email', (t) async {
      await pumpAccount(t, signedIn: true);
      expect(find.text('منى'), findsOneWidget);
      expect(find.text('mona@example.com'), findsOneWidget);
    });

    testWidgets('logout and deletion rows exist for a signed-in user',
        (t) async {
      await pumpAccount(t, signedIn: true);
      await scrollTo(t, find.text('تسجيل الخروج'));
      expect(find.text('تسجيل الخروج'), findsOneWidget);
      expect(find.text('حذف الحساب'), findsOneWidget);
    });

    testWidgets('guests see neither logout nor deletion', (t) async {
      await pumpAccount(t);
      expect(find.text('تسجيل الدخول'), findsOneWidget);
      await scrollTo(t, find.text('الدعم والسياسات'));
      expect(find.text('حذف الحساب'), findsNothing);
      expect(find.text('تسجيل الخروج'), findsNothing);
    });

    testWidgets('the deletion row opens the in-app deletion flow', (t) async {
      await pumpRouted(t, signedIn: true);
      await scrollTo(t, find.text('حذف الحساب'));
      await t.tap(find.text('حذف الحساب'));
      await t.pumpAndSettle();
      expect(find.text('route:/account/delete'), findsOneWidget);
    });

    testWidgets('logout asks first; cancel keeps the session', (t) async {
      final auth =
          RecordingAuth(const AuthState(bootstrapped: true, user: _user));
      await pumpAccount(t, auth: auth);
      await scrollTo(t, find.text('تسجيل الخروج'));
      await t.tap(find.text('تسجيل الخروج'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('logout-sheet')), findsOneWidget);
      expect(auth.logouts, 0);
      await t.tap(find.byKey(const ValueKey('logout-cancel')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('logout-sheet')), findsNothing);
      expect(auth.logouts, 0);
    });

    testWidgets('confirming the sheet signs out', (t) async {
      final auth =
          RecordingAuth(const AuthState(bootstrapped: true, user: _user));
      await pumpAccount(t, auth: auth);
      await scrollTo(t, find.text('تسجيل الخروج'));
      await t.tap(find.text('تسجيل الخروج'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('logout-confirm')));
      await t.pumpAndSettle();
      expect(auth.logouts, 1);
      expect(find.byKey(const ValueKey('logout-sheet')), findsNothing);
    });
  });
}

void policyRowTests() {
  group('area 7: policy rows', () {
    testWidgets('the stored page wins over a policy_urls link to another site',
        (t) async {
      _config = const AppConfig(policyUrls: {'terms': 'https://example.org/t'});
      addTearDown(() => _config = const AppConfig());
      final opened = <String>[];
      await pumpRouted(t, opened: opened);
      await scrollTo(t, find.text(Ar.terms));
      await t.tap(find.text(Ar.terms));
      await t.pumpAndSettle();
      expect(find.text('route:/policy/terms'), findsOneWidget);
      expect(opened, isEmpty);
    });

    testWidgets('all seven page rows show while /pages/overrides is unknown',
        (t) async {
      _active = null;
      await pumpRouted(t);
      for (final l in [
        Ar.faq,
        Ar.deliveryPage,
        Ar.returns,
        Ar.terms,
        Ar.privacy,
        Ar.contactUs,
        Ar.aboutPage,
      ]) {
        await scrollTo(t, find.text(l));
        expect(find.text(l), findsOneWidget, reason: l);
      }
    });

    testWidgets('a row whose page is not published is hidden', (t) async {
      _active = {'terms', 'privacy', 'faq'};
      addTearDown(() => _active = null);
      await pumpRouted(t);
      await t.pumpAndSettle();
      await scrollTo(t, find.text(Ar.terms));
      expect(find.text(Ar.terms), findsOneWidget);
      expect(find.text(Ar.privacy), findsOneWidget);
      expect(find.text(Ar.faq), findsOneWidget);
      expect(find.text(Ar.returns), findsNothing);
      expect(find.text(Ar.deliveryPage), findsNothing);
      expect(find.text(Ar.aboutPage), findsNothing);
    });

    for (final (row, slug) in [
      (Ar.terms, 'terms'),
      (Ar.privacy, 'privacy'),
      (Ar.returns, 'returns'),
    ]) {
      testWidgets('$row opens the in-app reader (/policy/$slug)', (t) async {
        await pumpRouted(t);
        await scrollTo(t, find.text(row));
        await t.tap(find.text(row));
        await t.pumpAndSettle();
        expect(find.text('route:/policy/$slug'), findsOneWidget);
      });
    }
  });
}
