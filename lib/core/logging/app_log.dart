import 'dart:developer' as developer;
import 'package:flutter/foundation.dart' show kReleaseMode;

/// Single logging entry point (no `print` anywhere in lib/). Output goes to the dev console
/// only; nothing is sent over the network. Release builds log nothing at all (kReleaseMode).
abstract final class AppLog {
  static void d(String message) {
    if (kReleaseMode) return;
    developer.log(message, name: 'wex', level: 500);
  }

  static void w(String message, [Object? error, StackTrace? stack]) {
    if (kReleaseMode) return;
    developer.log(message,
        name: 'wex', level: 900, error: error, stackTrace: stack);
  }

  static void e(String message, [Object? error, StackTrace? stack]) {
    if (kReleaseMode) return;
    developer.log(message,
        name: 'wex', level: 1000, error: error, stackTrace: stack);
  }
}
