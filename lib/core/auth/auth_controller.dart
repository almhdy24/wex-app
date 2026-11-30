import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../data/models/auth_tokens.dart';
import '../../data/models/user.dart';
import '../errors/failure.dart';
import '../logging/app_log.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'auth_repository.dart';
import 'token_store.dart';

/// Root providers.
final serverTimeApiProvider = Provider<ApiClient>((ref) => ApiClient());
final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());
final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => AuthRepository(ref.read(serverTimeApiProvider)));

/// Public OAuth client id of the backend's web client (not a secret); overridable per build.
const googleServerClientId = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
  defaultValue:
      '106015853692-ktr3bm0f597u8b7ad5dfimrps8ljna0t.apps.googleusercontent.com',
);

enum GoogleOutcome { ok, cancelled, failed }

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

  /// Native Google sign-in: obtains an ID token for the backend's web client.
  Future<GoogleOutcome> signInWithGoogle() async {
    lastGoogleFailure = null;
    final google = GoogleSignIn(
      serverClientId: googleServerClientId,
      scopes: const ['email', 'profile'],
    );
    try {
      final account = await google.signIn();
      if (account == null) return GoogleOutcome.cancelled;
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null) return GoogleOutcome.failed;
      await googleSignIn(idToken);
      return state.isAuthenticated ? GoogleOutcome.ok : GoogleOutcome.failed;
    } on ApiException catch (e) {
      lastGoogleFailure = e.failure;
      return GoogleOutcome.failed;
    } catch (e, st) {
      AppLog.w('google sign-in failed', e, st);
      return GoogleOutcome.failed;
    }
  }

  Future<void> logout() async {
    try {
      await _repo.logout(_tokens?.refreshToken ?? await _store.readRefresh());
    } on ApiException catch (e) {
      AppLog.w('logout call failed (ignored): ${e.failure}');
    }
    _tokens = null;
    _api.dio.options.headers.remove('Authorization');
    await _store.clear();
    if (mounted) state = state.copyWith(clearUser: true);
  }
}
