import 'dart:async';
import 'dart:ui' show VoidCallback;

import 'package:go_router/go_router.dart';

import 'notification_navigator.dart';

/// [NotificationNav] over the app's [GoRouter].
class GoRouterNotificationNav implements NotificationNav {
  final GoRouter router;
  const GoRouterNotificationNav(this.router);

  /// Path of the top screen. (`currentConfiguration.uri` does not follow imperative pushes,
  /// the last match does.)
  @override
  String get location {
    final c = router.routerDelegate.currentConfiguration;
    return c.isEmpty ? '/' : c.last.matchedLocation;
  }

  @override
  void push(String location) => unawaited(router.push<void>(location));

  @override
  VoidCallback addLocationListener(VoidCallback listener) {
    router.routerDelegate.addListener(listener);
    return () => router.routerDelegate.removeListener(listener);
  }
}
