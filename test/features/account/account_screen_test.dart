import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/presentation/account_screen.dart';
import 'package:wex_app/features/account/presentation/developer_credit.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';

import '../../support/harness.dart';

class _ConfigRepo extends AppConfigRepository {
  @override
  Future<AppConfig> cached() async => const AppConfig();
  @override
  Future<AppConfig> load() async => const AppConfig();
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
  await t.scrollUntilVisible(f, 200,
      scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
}

void main() {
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
