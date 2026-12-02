import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/strings.dart';
import '../../../data/models/product.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/buttons.dart';
import '../../../ui/chip_button.dart';
import '../../../ui/icons.dart';
import '../../../ui/product_image.dart';
import 'compare_controller.dart';

bool _compareOn(WidgetRef ref) =>
    ref.watch(appConfigProvider.select((s) => s.config.flag('compare')));

/// Add / remove the product from the comparison, with the "3 at most" message.
class CompareButton extends ConsumerWidget {
  final ProductListItem product;

  /// Compact chip-button (product action row) instead of the full-width button.
  final bool chip;
  const CompareButton({super.key, required this.product, this.chip = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_compareOn(ref) || !isComparable(product)) {
      return const SizedBox.shrink();
    }
    final selected = ref.watch(compareControllerProvider
        .select((l) => l.any((p) => p.id == product.id)));
    void toggle() {
      final r = ref.read(compareControllerProvider.notifier).toggle(product);
      if (r == CompareToggle.full) {
        AppToast.warning(context, Ar.compareFull);
      } else if (r == CompareToggle.added &&
          ref.read(compareControllerProvider).length >= 2) {
        AppToast.success(context, Ar.compareAdded,
            action: ToastAction(Ar.compare, () => context.push('/compare')));
      }
    }

    if (chip) {
      return ChipButton(
        label: Ar.compareChip,
        icon: selected ? LucideIcons.check : LucideIcons.scale,
        selected: selected,
        onPressed: toggle,
      );
    }
    return SecondaryButton(
      selected ? Ar.compareRemove : Ar.compareAdd,
      icon: selected ? LucideIcons.check : LucideIcons.scale,
      onPressed: toggle,
    );
  }
}

/// Strip above the bottom nav (a layout child of the shell, so it never covers content) while at
/// least one product is picked: thumbnails, then either the "pick one more" hint with a disabled
/// button (1 device) or the primary "قارن (n)" button (2 or 3). X clears the selection.
class CompareTray extends ConsumerWidget {
  const CompareTray({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(compareControllerProvider);
    if (picked.isEmpty || !_compareOn(ref)) return const SizedBox.shrink();
    final ready = picked.length >= 2;
    final go = PrimaryButton(Ar.compareBarCta(picked.length),
        expand: false,
        onPressed: ready ? () => context.push('/compare') : null);
    return Semantics(
      container: true,
      label: Ar.compareTrayLabel(picked.length),
      child: Material(
        color: context.wex.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.wex.line))),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
            child: Row(children: [
              for (final p in picked)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: SizedBox(
                    key: const ValueKey('compare-thumb'),
                    width: 40,
                    child: ProductPhoto(
                        url: p.thumbUrl,
                        aspectRatio: 1,
                        padding: 2,
                        memWidth: 120,
                        radius: BorderRadius.circular(Radii.tag)),
                  ),
                ),
              Expanded(
                child: ready
                    ? Align(
                        alignment: AlignmentDirectional.centerEnd, child: go)
                    : Row(children: [
                        Expanded(
                          child: Text(Ar.compareBarPickOne,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.wex.bodyS),
                        ),
                        const SizedBox(width: 8),
                        go,
                      ]),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: Ar.compareClear,
                  icon: const Icon(LucideIcons.x, size: 20),
                  onPressed: () =>
                      ref.read(compareControllerProvider.notifier).clear(),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
