import 'dart:async';
import 'dart:io' show HttpOverrides;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/app.dart';
import 'app/providers.dart';
import 'core/auth/auth_controller.dart';
import 'core/errors/crash_reporter.dart';
import 'core/network/happy_connect.dart';

void main() {
  // The zone, FlutterError.onError and PlatformDispatcher.onError all end in the same reporter.
  const reporter = NoopCrashReporter();
  guardedMain(reporter, () {
    WidgetsFlutterBinding.ensureInitialized();
    // Every HttpClient (API, probes, images) races IPv4 and IPv6 instead of waiting on a dead route.
    HttpOverrides.global = WexHttpOverrides();
    // Same behaviour on every Android version as the enforced edge-to-edge of Android 15+.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    installGlobalErrorHandlers(reporter);
    final container = ProviderContainer();

    // Initialize push (Firebase, token, channels, foreground, deep-links).
    container.read(pushServiceProvider).init();

    // Re-register the device token whenever the user becomes authenticated.
    container.listen<AuthState>(authControllerProvider, (prev, next) {
      if (next.isAuthenticated && (prev?.isAuthenticated != true)) {
        container.read(pushServiceProvider).registerCurrent();
      }
    });

    // Back online while a stored session could not be restored (launched offline): retry.
    container.listen<bool>(reachabilityProvider, (prev, online) {
      if (online && prev == false) {
        container.read(authControllerProvider.notifier).restoreIfNeeded();
      }
    });

    runApp(UncontrolledProviderScope(container: container, child: WexApp()));
  });
}
