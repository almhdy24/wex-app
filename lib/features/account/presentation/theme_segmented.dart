import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';

/// System / light / dark as one full-width segmented control (44 dp, three equal segments).
/// Applies instantly through [themeModeProvider], which persists the choice.
class ThemeSegmented extends ConsumerWidget {
  const ThemeSegmented({super.key});

  static const _options = [
    (ThemeMode.system, Ar.themeSystem),
    (ThemeMode.light, Ar.themeLight),
    (ThemeMode.dark, Ar.themeDark),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final p = context.wex;
    return Semantics(
      container: true,
      label: Ar.appearance,
      child: Container(
        key: const ValueKey('theme-segmented'),
        height: 44,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.surface2,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.control),
          border: Border.all(color: p.line),
        ),
        child: Row(children: [
          for (final (m, label) in _options)
            Expanded(
              child: Semantics(
                button: true,
                selected: mode == m,
                excludeSemantics: true,
                label: label,
                onTap: () => ref.read(themeModeProvider.notifier).set(m),
                child: GestureDetector(
                  key: ValueKey('theme-${m.name}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ref.read(themeModeProvider.notifier).set(m),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: mode == m ? p.primary : null,
                      borderRadius: BorderRadius.circular(Radii.control - 2),
                    ),
                    child: Center(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WexText.body.copyWith(
                              color: mode == m ? p.onPrimary : p.text,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
