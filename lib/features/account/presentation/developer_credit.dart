import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/utils/launchers.dart';
import '../../../l10n/tr.dart';
import '../../../ui/buttons.dart';

const developerSiteUrl = 'https://almhdy24.com/';
const developerRequestUrl = 'https://almhdy24.com/request/';

/// Opens a link outside the app. Overridden by a fake in tests.
final externalLinkOpenerProvider =
    Provider<Future<void> Function(String url)>((ref) => openUrl);

/// Developer credit at the foot of the Account screen: mark, one line (wraps to two at most,
/// no ellipsis), one action. The mark sits on a light chip so the dark green
/// stays visible in dark mode.
class DeveloperCredit extends ConsumerWidget {
  const DeveloperCredit({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.read(externalLinkOpenerProvider);
    return Semantics(
      container: true,
      label: tr('about.dev.label'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            key: const ValueKey('dev-identity'),
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: () => unawaited(open(developerSiteUrl)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Semantics(
                  image: true,
                  label: tr('about.dev.logoAlt'),
                  excludeSemantics: true,
                  child: Container(
                    width: 48,
                    height: 48,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color:
                          WexPalette.light.surface, // light chip in both themes
                      borderRadius: BorderRadius.circular(Radii.control),
                      border: Border.all(color: context.wex.line),
                    ),
                    child: Image.asset('assets/brand/elmahdi-dev-mark-256.png',
                        fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(tr('about.dev.line'),
                      maxLines: 2, style: context.wex.bodyS),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          SecondaryButton(tr('about.dev.cta'),
              onPressed: () => unawaited(open(developerRequestUrl))),
        ]),
      ),
    );
  }
}
