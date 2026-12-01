import 'package:flutter/material.dart';

import '../core/design/colors.g.dart';
import '../core/design/palette.dart';
import '../core/design/spacing.dart';
import '../core/design/typography.dart';

/// Solid navy primary (52px). The label keeps its width while [loading] (no layout jump).
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;
  final bool sun; // promo CTA only
  const PrimaryButton(this.label,
      {super.key,
      this.onPressed,
      this.icon,
      this.loading = false,
      this.expand = true,
      this.sun = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final fg = sun ? context.wex.onAccent : context.wex.onPrimary;
    final content = Stack(alignment: Alignment.center, children: [
      Opacity(
        opacity: loading ? 0 : 1,
        child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: 20, color: enabled ? fg : context.wex.disabled),
                const SizedBox(width: 8)
              ],
              Flexible(
                  child: Text(label,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
      ),
      if (loading)
        SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
    ]);
    // The theme's minimum size is full width (Size.fromHeight); a shrink-wrapped button inside a
    // Row would get an infinite minimum width and fail to lay out, so it overrides it.
    final style = FilledButton.styleFrom(
      minimumSize: expand ? null : const Size(0, 52),
      backgroundColor: sun ? WexColors.sun500 : null,
      foregroundColor: sun ? context.wex.text : null,
    );
    return SizedBox(
      width: expand ? double.infinity : null,
      height: 52,
      child: FilledButton(
          onPressed: enabled ? onPressed : null, style: style, child: content),
    );
  }
}

/// 1px line border, ink text (52px, or 44px when [compact]).
class SecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool compact;
  final bool expand;
  const SecondaryButton(this.label,
      {super.key,
      this.onPressed,
      this.icon,
      this.compact = false,
      this.expand = true});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: expand ? double.infinity : null,
        height: compact ? 44 : 52,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
              minimumSize: Size(0, compact ? 44 : 52),
              padding: const EdgeInsets.symmetric(horizontal: 12)),
          child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: context.wex.text),
                  const SizedBox(width: 8)
                ],
                Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WexText.body
                            .copyWith(fontWeight: FontWeight.w600))),
              ]),
        ),
      );
}

/// Square icon-only button (44px default) with a line border.
class IconSquareButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final Color? iconColor;
  const IconSquareButton(
      {super.key,
      required this.icon,
      required this.semanticLabel,
      this.onPressed,
      this.size = 44,
      this.iconColor});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semanticLabel,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: context.wex.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.control),
              side: BorderSide(color: context.wex.line),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.control),
              onTap: onPressed,
              child: Icon(icon, size: 22, color: iconColor ?? context.wex.text),
            ),
          ),
        ),
      );
}
