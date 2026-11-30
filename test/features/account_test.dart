import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/app_notification.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/account/data/api_account_repository.dart';
import 'package:wex_app/features/account/domain/account_deletion.dart';
import 'package:wex_app/features/account/presentation/account_controllers.dart';
import 'package:wex_app/features/account/presentation/account_widgets.dart';
import 'package:wex_app/features/account/presentation/delete_account_screen.dart';
import 'package:wex_app/features/notifications/notifications_screen.dart';
import 'package:wex_app/ui/buttons.dart';
import 'package:wex_app/ui/icons.dart';

import '../support/harness.dart';

const _user = User(
    id: 1,
    name: 'م',
    email: 'm@example.com',
    role: 'customer',
    googleLinked: true);

class _Auth extends FakeAuth {
  _Auth([super.s]);
  bool signedOutLocally = false;
  String? googleToken = 'id-token';
  @override
  Future<void> signOutLocally({bool deletion = true}) async {
    signedOutLocally = true;
    state = const AuthState(bootstrapped: true);
  }

  @override
  Future<String?> requestGoogleIdToken() async => googleToken;
}

class _Repo implements AccountRepository {
  final calls = <String>[];
  Failure? failSend;
  Failure? failRequest;
  @override
  Future<void> sendDeletionCode() async {
    calls.add('code');
    if (failSend != null) throw ApiException(failSend!);
  }

  @override
  Future<DeletionResult> requestDeletion(
      {String? code, String? idToken}) async {
    calls.add('request code=$code token=$idToken');
    if (failRequest != null) throw ApiException(failRequest!);
    return DeletionResult('pending', DateTime.utc(2026, 12, 20, 10), false);
  }

  @override
  Future<void> cancelDeletion() async => calls.add('cancel');
  @override
  Future<Map<String, Object?>> exportData() async => {
        'profile': {'name': 'م'}
      };
}

ProviderContainer _container(_Repo repo, _Auth auth,
    {DateTime Function()? now}) {
  final c = ProviderContainer(overrides: [
    accountRepositoryProvider.overrideWithValue(repo),
    authControllerProvider.overrideWith((ref) => auth),
    deletionControllerProvider
        .overrideWith((ref) => DeletionController(ref, repo, now: now)),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('DeletionController', () {
    test('emailed code: send, confirm, the device session is dropped',
        () async {
      final repo = _Repo();
      final auth = _Auth(const AuthState(bootstrapped: true, user: _user));
      final c = _container(repo, auth);
      final ctrl = c.read(deletionControllerProvider.notifier);
      await ctrl.sendCode();
      expect(c.read(deletionControllerProvider).step, DeletionStep.codeSent);
      expect(await ctrl.confirmWithCode(' 123456 '), isTrue);
      expect(repo.calls, ['code', 'request code=123456 token=null']);
      final s = c.read(deletionControllerProvider);
      expect(s.step, DeletionStep.done);
      expect(s.result!.scheduledAt, DateTime.utc(2026, 12, 20, 10));
      expect(auth.signedOutLocally, isTrue);
    });

    test('a malformed code never reaches the server', () async {
      final repo = _Repo();
      final c = _container(
          repo, _Auth(const AuthState(bootstrapped: true, user: _user)));
      final ctrl = c.read(deletionControllerProvider.notifier);
      expect(await ctrl.confirmWithCode('12345'), isFalse);
      expect(repo.calls, isEmpty);
      expect(c.read(deletionControllerProvider).error!.fieldError('code'),
          isNotNull);
    });

    test('a wrong code keeps the session and shows the field error', () async {
      final repo = _Repo()
        ..failRequest = const ValidationFailure('x', statusCode: 422, fields: {
          'code': ['الرمز غير صحيح']
        });
      final auth = _Auth(const AuthState(bootstrapped: true, user: _user));
      final c = _container(repo, auth);
      expect(
          await c
              .read(deletionControllerProvider.notifier)
              .confirmWithCode('123456'),
          isFalse);
      expect(auth.signedOutLocally, isFalse);
      expect(c.read(deletionControllerProvider).error!.fieldError('code'),
          'الرمز غير صحيح');
    });

    test('Google confirmation sends the id_token', () async {
      final repo = _Repo();
      final c = _container(
          repo, _Auth(const AuthState(bootstrapped: true, user: _user)));
      expect(
          await c.read(deletionControllerProvider.notifier).confirmWithGoogle(),
          isTrue);
      expect(repo.calls.single, 'request code=null token=id-token');
    });

    test('a closed Google dialog is reported, nothing is sent', () async {
      final repo = _Repo();
      final auth = _Auth(const AuthState(bootstrapped: true, user: _user))
        ..googleToken = null;
      final c = _container(repo, auth);
      expect(
          await c.read(deletionControllerProvider.notifier).confirmWithGoogle(),
          isFalse);
      expect(repo.calls, isEmpty);
      expect(c.read(deletionControllerProvider).error!.message,
          Ar.deleteGoogleFailed);
    });

    test('resending the code is held back for a minute', () async {
      var now = DateTime(2026, 1, 1, 12);
      final repo = _Repo();
      final c = _container(
          repo, _Auth(const AuthState(bootstrapped: true, user: _user)),
          now: () => now);
      final ctrl = c.read(deletionControllerProvider.notifier);
      await ctrl.sendCode();
      await ctrl.sendCode();
      expect(repo.calls, ['code']);
      expect(
          c.read(deletionControllerProvider).error, isA<RateLimitedFailure>());
      now = now.add(const Duration(seconds: 61));
      await ctrl.sendCode();
      expect(repo.calls, ['code', 'code']);
    });

    test('a rate limited send keeps the server wait time', () async {
      final repo = _Repo()
        ..failSend = const RateLimitedFailure('x',
            retryAfter: Duration(seconds: 120), statusCode: 429);
      final c = _container(
          repo, _Auth(const AuthState(bootstrapped: true, user: _user)),
          now: () => DateTime(2026, 1, 1));
      final ctrl = c.read(deletionControllerProvider.notifier);
      await ctrl.sendCode();
      expect(ctrl.resendWait(), 120);
    });
  });

  group('account data and links', () {
    test('deletion answer is parsed (scheduled date, already pending)', () {
      expect(
          DeletionResult.fromJson({
            'status': 'pending',
            'scheduled_at': '2026-12-20T10:00:00Z',
            'already_pending': true
          }).alreadyPending,
          isTrue);
      expect(DeletionResult.fromJson(null).scheduledAt, isNull);
      expect(ApiAccountRepository(ApiClient()), isA<AccountRepository>());
    });

    test('/me deletion_scheduled_at drives the pending banner', () {
      final u = User.fromJson({
        'id': 1,
        'name': 'م',
        'email': 'a@b.c',
        'deletion_scheduled_at': '2026-12-20T10:00:00Z'
      });
      expect(pendingDeletionDate(u), DateTime.utc(2026, 12, 20, 10));
      expect(pendingDeletionDate(_user), isNull);
      expect(pendingDeletionDate(null), isNull);
    });

    test('export is readable JSON text', () {
      final t = exportToJsonText({
        'profile': {'name': 'محمد'}
      });
      expect(t, contains('محمد'));
      expect(t, contains('\n  "profile"'));
    });

    test('deletion code is exactly six digits', () {
      expect(isValidDeletionCode('123456'), isTrue);
      expect(isValidDeletionCode('12345'), isFalse);
      expect(isValidDeletionCode('12345a'), isFalse);
    });

    test('policy links: store paths and https only', () {
      expect(resolvePolicyUrl('/terms', origin: 'https://wex.example'),
          'https://wex.example/terms');
      expect(
          resolvePolicyUrl('https://example.org/p'), 'https://example.org/p');
      expect(resolvePolicyUrl('//evil.example/x'), isNull);
      expect(resolvePolicyUrl('javascript:alert(1)'), isNull);
      expect(resolvePolicyUrl('http://example.org'), isNull);
      expect(resolvePolicyUrl(''), isNull);
    });

    test('policy urls come from app-config with default paths', () {
      final c = AppConfig.fromJson({
        'policy_urls': {'privacy': 'https://example.org/privacy', 'terms': ''}
      });
      expect(c.policyUrl('privacy'), 'https://example.org/privacy');
      expect(c.policyUrl('terms'), '/terms');
      expect(c.policyUrl('returns'), '/returns');
      expect(AppConfig.defaults.policyUrl('privacy'), '/privacy-policy');
    });

    test('clearing local data on sign-out keeps the cart, deletion removes it',
        () async {
      final kv = MemoryKeyValueStore({
        LocalKeys.wishlistGuest: '[]',
        LocalKeys.recentSearches: '[]',
        LocalKeys.recentlyViewed: '[]',
        LocalKeys.compare: '[]',
        LocalKeys.cart: '[1]',
        LocalKeys.reviewPrompt: '{}',
        'wex_theme_mode': 'dark',
      });
      await clearLocalData(kv);
      expect(kv.data.keys, containsAll([LocalKeys.cart, 'wex_theme_mode']));
      expect(kv.data.containsKey(LocalKeys.compare), isFalse);
      expect(kv.data.containsKey(LocalKeys.recentlyViewed), isFalse);
      await clearLocalData(kv, deletion: true);
      expect(kv.data.keys, ['wex_theme_mode']);
    });
  });

  group('notification types', () {
    AppNotification n(String type, {Map<String, Object?>? data}) =>
        AppNotification.fromJson({
          'id': 1,
          'type': type,
          'title': 't',
          'body': 'b',
          if (data != null) 'data': data,
        });

    test('alerts are promos with their own icons', () {
      expect(n('back_in_stock').isPromo, isTrue);
      expect(n('price_alert').isPromo, isTrue);
      expect(n('order_created').isPromo, isFalse);
      expect(notificationIcon('back_in_stock'), LucideIcons.packageCheck);
      expect(notificationIcon('price_alert'), LucideIcons.tag);
      expect(notificationIcon('account_deletion_requested'), LucideIcons.userX);
      expect(notificationIcon('account_deletion_cancelled'),
          LucideIcons.userCheck);
    });

    test('taps go to the product, or the account for account notices', () {
      expect(n('back_in_stock', data: {'url': '/products/hp'}).route,
          '/products/hp');
      expect(n('account_deletion_requested').route, '/account');
      expect(n('account_deletion_cancelled').route, '/account');
      expect(n('announcement').route, isNull);
    });
  });

  group('delete account screen', () {
    testWidgets('code step fits 320x568 with the keyboard up, CTA reachable',
        (t) async {
      useSmallPhoneWithKeyboard(t);
      final repo = _Repo();
      final auth = _Auth(const AuthState(bootstrapped: true, user: _user));
      await pumpScreen(t, const DeleteAccountScreen(), overrides: [
        accountRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith((ref) => auth),
      ]);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text(Ar.deleteSendCode));
      await t.tap(find.text(Ar.deleteSendCode));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(Ar.deleteConfirm), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, Ar.deleteConfirm).hitTestable(),
          findsOneWidget);
      await t.enterText(find.byType(TextField), '12');
      await t.tap(find.widgetWithText(PrimaryButton, Ar.deleteConfirm));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(Ar.verifyCodeLen),
          findsOneWidget); // inline, under the field
      expect(repo.calls, ['code']);
      expect(t.takeException(), isNull);
    });

    testWidgets('done step shows the scheduled date and the undo hint',
        (t) async {
      final repo = _Repo();
      final auth = _Auth(const AuthState(bootstrapped: true, user: _user));
      await pumpScreen(t, const DeleteAccountScreen(), overrides: [
        accountRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith((ref) => auth),
      ]);
      await t.tap(find.text(Ar.deleteSendCode));
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(find.byType(TextField), '123456');
      await t.tap(find.widgetWithText(PrimaryButton, Ar.deleteConfirm));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(Ar.deleteRequested), findsOneWidget);
      expect(find.textContaining('ديسمبر 2026'), findsOneWidget);
      expect(find.text(Ar.deleteUndoHint), findsOneWidget);
    });
  });

  testWidgets('pending deletion banner offers cancel', (t) async {
    final repo = _Repo();
    final auth = _Auth(AuthState(
        bootstrapped: true,
        user: User(
            id: 1,
            name: 'م',
            email: 'm@example.com',
            role: 'customer',
            deletionScheduledAt: DateTime.utc(2026, 12, 20))));
    await pumpScreen(t, const Scaffold(body: PendingDeletionBanner()),
        overrides: [
          accountRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith((ref) => auth),
        ]);
    expect(find.textContaining('20 ديسمبر 2026'), findsOneWidget);
    expect(find.text(Ar.deletionCancel), findsOneWidget);
  });
}
