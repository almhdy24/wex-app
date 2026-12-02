import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/palette.dart';
import '../../../core/utils/launchers.dart';
import '../../../l10n/tr.dart';

const developerSiteUrl = 'https://almhdy24.com/';

/// Opens a link outside the app. Overridden by a fake in tests.
final externalLinkOpenerProvider =
    Provider<Future<void> Function(String url)>((ref) => openUrl);

/// Developer credit under the version line of the Account screen: one muted, tappable line
/// (wraps to two at most, no ellipsis) with a 44 dp hit area. No card, logo or button.
class DeveloperCredit extends ConsumerWidget {
  const DeveloperCredit({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.read(externalLinkOpenerProvider);
    return Semantics(
      link: true,
      child: InkWell(
        key: const ValueKey('dev-credit'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => unawaited(open(developerSiteUrl)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: Text(tr('about.dev.line'),
                maxLines: 2,
                textAlign: TextAlign.center,
                style: context.wex.label),
          ),
        ),
      ),
    );
  }
}
