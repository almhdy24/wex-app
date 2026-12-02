import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connectivity_service.dart';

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

final netDiagnosticsProvider =
    StateNotifierProvider<NetDiagnostics, NetEvent?>((ref) => NetDiagnostics());
