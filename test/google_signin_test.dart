import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/auth/auth_repository.dart';
import 'package:wex_app/core/auth/token_store.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/auth_tokens.dart';
import 'package:wex_app/data/models/user.dart';
import 'package:wex_app/features/auth/login_screen.dart';
import 'package:wex_app/ui/app_toast.dart';

import 'support/harness.dart';

class _NoStore extends TokenStore {
  @override
  Future<String?> readRefresh() async => null;
  @override
  Future<void> writeRefresh(String token) async {}
  @override
  Future<void> clear() async {}
}

class _Repo extends AuthRepository {
  final Object? error;
  _Repo(this.error) : super(ApiClient());
  String? seen;
  @override
  Future<({AuthTokens tokens, User user})> googleSignIn(String idToken) async {
    seen = idToken;
    final e = error;
    if (e != null) throw e;
    return (
      tokens: AuthTokens(accessToken: 'a', refreshToken: 'r', expiresIn: 900),
      user: const User(id: 1, name: 'س', email: 'a@b.c', role: 'customer'),
    );
  }
}

ProviderContainer _container(GoogleTokenSource source, _Repo repo) {
  final c = ProviderContainer(overrides: [
    tokenStoreProvider.overrideWithValue(_NoStore()),
    authRepositoryProvider.overrideWithValue(repo),
    googleTokenSourceProvider.overrideWithValue(source),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('AuthController.signInWithGoogle separates Google from our API', () {
    test('API refuses a valid Google token: apiFailed with the API failure',
        () async {
      const failure = UnauthorizedFailure('رمز Google غير مقبول.',
          statusCode: 401, requestId: 'REQ-77');
      final repo = _Repo(const ApiException(failure));
      final c = _container(() async => const GoogleToken.ok('id-token'), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.apiFailed);
      expect(repo.seen, 'id-token');
      expect(auth.lastGoogleFailure, same(failure));
    });

    test('API unreachable after the token: apiFailed (network), not Google',
        () async {
      final repo = _Repo(const ApiException(NetworkFailure()));
      final c = _container(() async => const GoogleToken.ok('id-token'), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.apiFailed);
      expect(auth.lastGoogleFailure, isA<NetworkFailure>());
    });

    test(
        'API answers with something unusable: apiFailed, never the Google message',
        () async {
      final repo = _Repo(StateError('bad shape'));
      final c = _container(() async => const GoogleToken.ok('id-token'), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.apiFailed);
      expect(auth.lastGoogleFailure, isA<UnknownFailure>());
    });

    test('Google plugin throws: failed (Google side), API never called',
        () async {
      final repo = _Repo(null);
      final c =
          _container(() async => throw StateError('sign_in_failed'), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.failed);
      expect(repo.seen, isNull);
      expect(auth.lastGoogleFailure, isNull);
    });

    test('Google gives no ID token: failed (Google side)', () async {
      final repo = _Repo(null);
      final c = _container(() async => const GoogleToken.none(), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.failed);
      expect(repo.seen, isNull);
    });

    test('dialog closed: cancelled', () async {
      final c =
          _container(() async => const GoogleToken.cancelled(), _Repo(null));
      expect(await c.read(authControllerProvider.notifier).signInWithGoogle(),
          GoogleOutcome.cancelled);
    });

    test('everything fine: ok and signed in', () async {
      final repo = _Repo(null);
      final c = _container(() async => const GoogleToken.ok('t'), repo);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.signInWithGoogle(), GoogleOutcome.ok);
      expect(c.read(authControllerProvider).isAuthenticated, isTrue);
    });
  });

  group('LoginScreen shows the matching message', () {
    Future<FakeAuth> open(WidgetTester t, GoogleOutcome o, [Failure? f]) async {
      final auth = FakeAuth()
        ..googleOutcome = o
        ..lastGoogleFailure = f;
      AppToast.navigatorKey = null;
      await pumpScreen(t, const LoginScreen(), overrides: [
        authControllerProvider.overrideWith((ref) => auth),
      ]);
      await t.tap(find.text(Ar.googleContinue));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      return auth;
    }

    testWidgets(
        'API refused: the API message and a details action, not the Google text',
        (t) async {
      await open(
          t,
          GoogleOutcome.apiFailed,
          const UnauthorizedFailure('هذا الحساب غير مفعّل عندنا.',
              statusCode: 401, requestId: 'REQ-77'));
      expect(find.textContaining('هذا الحساب غير مفعّل عندنا'), findsOneWidget);
      expect(find.textContaining('عبر Google'), findsNothing);
      expect(find.text(Ar.errDetails), findsOneWidget,
          reason: 'the request id sits behind the details action');
      await t.pump(const Duration(seconds: 9));
    });

    testWidgets(
        'API unreachable after the token: the network message with a retry',
        (t) async {
      await open(t, GoogleOutcome.apiFailed, const NetworkFailure());
      expect(find.textContaining('لا يوجد اتصال'), findsOneWidget);
      expect(find.textContaining('عبر Google'), findsNothing);
      await t.pump(const Duration(seconds: 9));
    });

    testWidgets('Google side failure keeps the Google message', (t) async {
      await open(t, GoogleOutcome.failed);
      expect(
          find.textContaining('تعذّر تسجيل الدخول عبر Google'), findsOneWidget);
      await t.pump(const Duration(seconds: 9));
    });
  });
}
