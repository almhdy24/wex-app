import 'dart:async';
import 'dart:io' show Directory, Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/env.dart';
import '../../data/models/auth_tokens.dart';
import '../../data/models/user.dart';
import '../../data/repositories/me_repository.dart';
import '../errors/failure.dart';
import '../logging/app_log.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../network/snapshot_reader.dart';
import '../network/swr_cache.dart';
import '../network/swr_disk.dart';
import '../storage/key_value_store.dart';
import '../storage/storage_providers.dart';
import 'auth_repository.dart';
import 'token_store.dart';

/// Root providers.
final serverTimeApiProvider = Provider<ApiClient>((ref) => ApiClient(
    snapshots: SnapshotReader(),
    cache: SwrCache(
        version: '${Env.appVersion}+v$kDiskCacheFormat',
        // Widget tests run in a fake-async zone where real file I/O never completes.
        disk: Platform.environment.containsKey('FLUTTER_TEST')
            ? null
            : FileSwrDisk(() async => Directory(
                '${(await getApplicationSupportDirectory()).path}/swr')))));

/// This device's FCM token (set by the push service once known); sent with /auth/logout.
final pushTokenProvider = StateProvider<String?>((ref) => null);
final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());
final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => AuthRepository(ref.read(serverTimeApiProvider)));

/// Public OAuth client id of the backend's web client (not a secret); overridable per build.
const googleServerClientId = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
  defaultValue:
      '106015853692-ktr3bm0f597u8b7ad5dfimrps8ljna0t.apps.googleusercontent.com',
);

/// ok: signed in. cancelled: the customer closed the Google dialog. failed: GOOGLE side (no
/// account, no ID token, plugin error): Google copy. apiFailed: Google gave a token but OUR API
/// refused or could not be reached: the API's own message ([AuthController.lastGoogleFailure]).
enum GoogleOutcome { ok, cancelled, failed, apiFailed }

/// What the Google dialog produced.
class GoogleToken {
  final String? idToken;
  final bool cancelled;
  const GoogleToken.ok(String this.idToken) : cancelled = false;
  const GoogleToken.cancelled()
      : idToken = null,
        cancelled = true;

  /// Signed in on Google's side but no ID token came back.
  const GoogleToken.none()
      : idToken = null,
        cancelled = false;
}

/// Gets an ID token from Google (platform plugin). Throws on a Google-side error.
typedef GoogleTokenSource = Future<GoogleToken> Function();

Future<GoogleToken> platformGoogleToken() async {
  final google = GoogleSignIn(
    serverClientId: googleServerClientId,
    scopes: const ['email', 'profile'],
  );
  final account = await google.signIn();
  if (account == null) return const GoogleToken.cancelled();
  final id = (await account.authentication).idToken;
  return id == null ? const GoogleToken.none() : GoogleToken.ok(id);
}

/// Test seam: the Google dialog.
final googleTokenSourceProvider =
    Provider<GoogleTokenSource>((ref) => platformGoogleToken);

class AuthState {
  final User? user;
  final bool loading;
  final bool bootstrapped;

  /// Bumped each time a signed-in session could not be renewed; the app shows ONE re-login
  /// sheet per bump (see SessionGate).
  final int expiredCount;
  const AuthState({
    this.user,
    this.loading = false,
    this.bootstrapped = false,
    this.expiredCount = 0,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    User? user,
    bool? loading,
    bool? bootstrapped,
    int? expiredCount,
    bool clearUser = false,
  }) =>
      AuthState(
        user: clearUser ? null : (user ?? this.user),
        loading: loading ?? this.loading,
        bootstrapped: bootstrapped ?? this.bootstrapped,
        expiredCount: expiredCount ?? this.expiredCount,
      );
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
    (ref) => AuthController(ref));

class AuthController extends StateNotifier<AuthState> {
  final Ref _ref;
  AuthTokens? _tokens;
  Future<bool>? _refreshing;

  AuthController(this._ref) : super(const AuthState()) {
    _api.refreshSession = refreshSession;
    unawaited(_bootstrap());
  }

  ApiClient get _api => _ref.read(serverTimeApiProvider);
  AuthRepository get _repo => _ref.read(authRepositoryProvider);
  TokenStore get _store => _ref.read(tokenStoreProvider);

  /// A refresh failure that means "this token is dead" (as opposed to being offline).
  static bool _definitive(Failure f) =>
      f is UnauthorizedFailure ||
      f is ForbiddenFailure ||
      f is AccountInactiveFailure ||
      f is NotFoundFailure ||
      f is ValidationFailure;

  Future<void> _bootstrap() async {
    await restoreIfNeeded();
    if (mounted) state = state.copyWith(bootstrapped: true);
  }

  /// Restores the session from the stored refresh token. A transient failure (offline,
  /// timeout, 5xx) keeps the token so the user stays signed in once the network is back.
  Future<void> restoreIfNeeded() async {
    if (state.isAuthenticated) return;
    final rt = await _store.readRefresh();
    if (rt == null) return;
    try {
      final res = await _repo.refresh(rt);
      await _apply(res.tokens, res.user);
    } on ApiException catch (e) {
      if (_definitive(e.failure)) await _store.clear();
      AppLog.w('session restore failed: ${e.failure}');
    }
  }

  Future<void> _apply(AuthTokens tokens, User user) async {
    _tokens = tokens;
    _api.dio.options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
    if (tokens.refreshToken != null) {
      await _store.writeRefresh(tokens.refreshToken!);
    }
    if (mounted) state = state.copyWith(user: user, loading: false);
  }

  /// Single-flight token refresh used by [ApiClient] on 401. True = new token installed.
  Future<bool> refreshSession() =>
      _refreshing ??= _doRefresh().whenComplete(() {
        _refreshing = null;
      });

  Future<bool> _doRefresh() async {
    final rt = _tokens?.refreshToken ?? await _store.readRefresh();
    if (rt == null) {
      _expire();
      return false;
    }
    try {
      final res = await _repo.refresh(rt);
      await _apply(res.tokens, res.user);
      return true;
    } on ApiException catch (e) {
      if (_definitive(e.failure)) {
        await _store.clear();
        _expire();
      }
      return false;
    }
  }

  /// The signed-in session is gone: drop credentials and ask for ONE re-login.
  void _expire() {
    if (!mounted || !state.isAuthenticated) return;
    _tokens = null;
    _api.dio.options.headers.remove('Authorization');
    state =
        state.copyWith(clearUser: true, expiredCount: state.expiredCount + 1);
  }

  Future<void> requestEmailOtp(String email) => _repo.requestEmailOtp(email);

  Future<void> verifyEmailOtp(
      {required String email, required String code, String? name}) async {
    state = state.copyWith(loading: true);
    try {
      final res =
          await _repo.verifyEmailOtp(email: email, code: code, name: name);
      await _apply(res.tokens, res.user);
    } finally {
      if (mounted) state = state.copyWith(loading: false);
    }
  }

  Future<void> googleSignIn(String idToken) async {
    state = state.copyWith(loading: true);
    try {
      final res = await _repo.googleSignIn(idToken);
      await _apply(res.tokens, res.user);
    } finally {
      if (mounted) state = state.copyWith(loading: false);
    }
  }

  /// Failure of the last [signInWithGoogle] that ended in [GoogleOutcome.failed].
  Failure? lastGoogleFailure;

  /// Native Google sign-in in two separate steps, so the customer sees the right message:
  ///  1. Google gives an ID token (any failure here is [GoogleOutcome.failed]);
  ///  2. our API accepts it (any failure here is [GoogleOutcome.apiFailed], with
  ///     [lastGoogleFailure] holding the API's own message and request id).
  Future<GoogleOutcome> signInWithGoogle() async {
    lastGoogleFailure = null;
    final GoogleToken token;
    try {
      token = await _ref.read(googleTokenSourceProvider)();
    } catch (e, st) {
      AppLog.w('google sign-in failed (Google side)', e, st);
      return GoogleOutcome.failed;
    }
    if (token.cancelled) return GoogleOutcome.cancelled;
    final idToken = token.idToken;
    if (idToken == null) return GoogleOutcome.failed;
    try {
      await googleSignIn(idToken);
    } on ApiException catch (e) {
      lastGoogleFailure = e.failure;
      return GoogleOutcome.apiFailed;
    } catch (e, st) {
      // The API answered with something we could not use (token was obtained: not a Google error).
      AppLog.w('google sign-in failed (API side)', e, st);
      lastGoogleFailure = UnknownFailure(newReference());
      return GoogleOutcome.apiFailed;
    }
    if (state.isAuthenticated) return GoogleOutcome.ok;
    lastGoogleFailure = UnknownFailure(newReference());
    return GoogleOutcome.apiFailed;
  }

  /// Fresh Google ID token for re-authentication (account deletion), without signing in again.
  /// Null when the customer closed the Google dialog.
  Future<String?> requestGoogleIdToken() async {
    final google = GoogleSignIn(
      serverClientId: googleServerClientId,
      scopes: const ['email', 'profile'],
    );
    try {
      await google
          .signOut(); // force the account chooser: this is a fresh confirmation
      final account = await google.signIn();
      if (account == null) return null;
      return (await account.authentication).idToken;
    } catch (e, st) {
      AppLog.w('google re-authentication failed', e, st);
      return null;
    }
  }

  /// Re-reads /me (pending deletion date, notification preference).
  Future<void> refreshProfile() async {
    if (!state.isAuthenticated) return;
    try {
      final me = await MeRepository(_api).me();
      if (mounted) state = state.copyWith(user: me);
    } on ApiException catch (e) {
      AppLog.w('profile refresh failed: ${e.failure}');
    }
  }

  Future<void> logout() async {
    try {
      await _repo.logout(_tokens?.refreshToken ?? await _store.readRefresh(),
          pushToken: _ref.read(pushTokenProvider));
    } on ApiException catch (e) {
      AppLog.w('logout call failed (ignored): ${e.failure}');
    }
    await _forget(deletion: false);
  }

  /// The server already revoked every session (account deletion requested): forget the session and
  /// the account's data on this device without calling the API.
  Future<void> signOutLocally({bool deletion = true}) =>
      _forget(deletion: deletion);

  Future<void> _forget({required bool deletion}) async {
    _tokens = null;
    _api.dio.options.headers.remove('Authorization');
    await _store.clear();
    await clearLocalData(_ref.read(keyValueStoreProvider), deletion: deletion);
    if (mounted) state = state.copyWith(clearUser: true);
  }
}
