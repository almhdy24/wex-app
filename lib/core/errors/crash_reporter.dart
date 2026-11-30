import 'dart:async';
import 'package:flutter/foundation.dart';
import '../logging/app_log.dart';

/// Where unhandled errors go. The default is a no-op (nothing leaves the device); a real
/// backend (Crashlytics, Sentry...) can implement this later without touching call sites.
/// None is installed today.
abstract interface class CrashReporter {
  void recordError(Object error, StackTrace? stack, {bool fatal = false});
}

class NoopCrashReporter implements CrashReporter {
  const NoopCrashReporter();
  @override
  void recordError(Object error, StackTrace? stack, {bool fatal = false}) {}
}

/// Wires every Dart/Flutter error path to [AppLog] and [reporter]:
/// FlutterError.onError, PlatformDispatcher.onError and (via [guardedMain]) the zone.
void installGlobalErrorHandlers(CrashReporter reporter) {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLog.e('FlutterError', details.exception, details.stack);
    reporter.recordError(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.e('Uncaught platform error', error, stack);
    reporter.recordError(error, stack, fatal: true);
    return true;
  };
}

/// Runs [body] in a guarded zone so async errors that escape everything else are reported.
void guardedMain(CrashReporter reporter, FutureOr<void> Function() body) {
  runZonedGuarded<Future<void>>(() async => body(), (error, stack) {
    AppLog.e('Uncaught zone error', error, stack);
    reporter.recordError(error, stack, fatal: true);
  });
}
