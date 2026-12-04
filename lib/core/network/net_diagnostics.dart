import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/failure.dart';

/// One request outcome worth showing in the closed-testing diagnostics line: the URL PATH (never
/// the query, never a token or an email) plus the HTTP status, or the exception type when no
/// response arrived.
@immutable
class NetEvent {
  final String path;
  final int? status;
  final String? error;
  const NetEvent(this.path, {this.status, this.error});

  /// A 2xx answer: not worth reporting as a problem.
  bool get ok => status != null && status! >= 200 && status! < 300;

  /// "/orders  401" or "/orders  connectionError/SocketException".
  String get line => '$path  ${status ?? error ?? ''}';

  static final _opaque = RegExp(r'^[A-Za-z0-9_\-.~]{24,}$');

  /// Keeps only the path; masks segments that could carry a secret (an email, a long token).
  static String sanitizePath(String raw) {
    final cut = raw.split('?').first.split('#').first;
    final parts = cut.split('/').map((seg) {
      if (seg.contains('@') || seg.contains('%40') || _opaque.hasMatch(seg)) {
        return ':x';
      }
      return seg;
    });
    return parts.join('/');
  }

  /// Exception type only (`connectionError/SocketException`): messages can hold hosts or URLs.
  static String errorType(DioException e) {
    final inner = e.error;
    return inner == null || inner is Failure
        ? e.type.name
        : '${e.type.name}/${inner.runtimeType}';
  }

  @override
  bool operator ==(Object other) =>
      other is NetEvent &&
      other.path == path &&
      other.status == status &&
      other.error == error;
  @override
  int get hashCode => Object.hash(path, status, error);
}

/// The last failing request outcome (path + status, or exception type). Shown in the
/// closed-testing build only (see `Env.showAuthDebug`); never holds a token, email or query.
class NetDiagnostics extends StateNotifier<NetEvent?> {
  NetDiagnostics() : super(null);

  /// A failure replaces the previous one; a 2xx clears it only when it is the same path, so an
  /// unrelated success never hides the call that is actually broken.
  void record(NetEvent e) {
    if (e.ok) {
      if (state?.path == e.path) state = null;
    } else {
      state = e;
    }
  }
}

/// Closed-testing only: how the last connect went (network type, resolver result, address families
/// tried, outcomes, durations). Families and exception types only; never an address, URL or body.
final connectTraceProvider = StateProvider<String?>((ref) => null);

final netDiagnosticsProvider =
    StateNotifierProvider<NetDiagnostics, NetEvent?>((ref) => NetDiagnostics());
