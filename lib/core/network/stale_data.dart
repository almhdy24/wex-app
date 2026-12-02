import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When the saved copy currently shown was fetched, or null while everything shown is fresh.
/// Set when the network could not refresh a catalogue answer (cold start offline, 5xx, timeout);
/// cleared by the next successful catalogue answer. Keeps the OLDEST age while several are stale.
class StaleSince extends StateNotifier<DateTime?> {
  StaleSince() : super(null);

  void served(DateTime fetchedAt) {
    final cur = state;
    if (cur == null || fetchedAt.isBefore(cur)) state = fetchedAt;
  }

  void fresh() {
    if (state != null) state = null;
  }
}

final staleSinceProvider =
    StateNotifierProvider<StaleSince, DateTime?>((ref) => StaleSince());
