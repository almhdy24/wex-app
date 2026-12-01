import 'dart:ui' show VoidCallback;

import 'notification_router.dart';

/// The bit of the router the navigator needs (a fake in tests, [GoRouter] in the app).
abstract interface class NotificationNav {
  /// Current path, e.g. `/orders/WEX-1`.
  String get location;
  void push(String location);

  /// Calls [listener] on every navigation; returns the function that removes it.
  VoidCallback addLocationListener(VoidCallback listener);
}

typedef AuthSnapshot = ({bool bootstrapped, bool signedIn});

/// Opens the screen a tapped notification points to, for every way a tap arrives
/// (cold start, background tap, foreground local notification).
///
///  - the destination always comes from [NotificationRouter] (never from the payload);
///  - the session is restored first: a tap before that waits instead of looking signed out;
///  - signed out: shows login, keeps the destination, continues to it after sign-in; closing
///    login without signing in drops it.
class NotificationNavigator {
  final NotificationNav nav;
  final AuthSnapshot Function() auth;
  NotificationNavigator({required this.nav, required this.auth});

  String? _pending;
  bool _loginShown = false;
  VoidCallback? _stopListening;

  static bool _isLogin(String l) =>
      l == '/login' ||
      l.startsWith('/login?') ||
      l == '/verify' ||
      l.startsWith('/verify?');

  /// A notification was tapped.
  void open(Map<String, Object?>? data) {
    final target = NotificationRouter.locationFor(data);
    if (target == null) return;
    if (_pending == null) _loginShown = false; // login may already be on screen
    _pending = target;
    _continue();
  }

  /// Call whenever the auth state changes.
  void onAuthChanged() => _continue();

  void _continue() {
    final target = _pending;
    if (target == null) return;
    final a = auth();
    // Session not known yet: onAuthChanged resumes once it is.
    if (!a.bootstrapped) return;
    if (!a.signedIn) {
      if (!_loginShown) {
        _loginShown = true;
        _watchLogin();
        nav.push('/login');
      }
      return;
    }
    if (_isLogin(nav.location)) {
      // Sign-in just finished: let the login screens close first, then continue.
      _watchLogin();
      return;
    }
    _finish();
    if (nav.location != target) nav.push(target);
  }

  void _watchLogin() {
    _stopListening ??= nav.addLocationListener(() {
      if (_pending == null) {
        _finish();
        return;
      }
      if (_isLogin(nav.location)) return;
      if (auth().signedIn) {
        _continue();
      } else if (_loginShown) {
        // Login closed without signing in: forget the destination.
        _finish();
      }
    });
  }

  void _finish() {
    _pending = null;
    _loginShown = false;
    _stopListening?.call();
    _stopListening = null;
  }

  void dispose() => _finish();
}
