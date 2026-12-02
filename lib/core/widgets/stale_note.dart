import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/palette.dart';
import '../design/typography.dart';
import '../network/stale_data.dart';
import '../strings.dart';

/// Muted "آخر تحديث قبل N دقيقة" line, shown whenever saved (stale) data is on screen and takes
/// no height otherwise.
class StaleNote extends ConsumerWidget {
  /// Test seam for the clock.
  final DateTime Function() now;
  const StaleNote({super.key, this.now = DateTime.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final since = ref.watch(staleSinceProvider);
    if (since == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(Ar.lastUpdated(now().difference(since)),
          key: const Key('stale-note'),
          style: WexText.caption.copyWith(color: context.wex.muted)),
    );
  }
}
