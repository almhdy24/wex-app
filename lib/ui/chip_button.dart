import 'package:flutter/material.dart';

import '../core/design/palette.dart';
import '../core/design/spacing.dart';
import '../core/design/typography.dart';

/// Compact (44 px) outlined action: icon + one-line label that scales down instead of
/// wrapping or being cut. Three of them sit in one equal-width row on the product screen.
class ChipButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;
  const ChipButton(
      {super.key,
      required this.label,
      required this.icon,
      this.onPressed,
      this.selected = false});

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? p.primarySoft : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          side: BorderSide(color: selected ? p.primary : p.line),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.control)),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 18, color: p.text),
                  const SizedBox(width: 6),
                  Text(label,
                      maxLines: 1,
                      softWrap: false,
                      style: WexText.body.copyWith(
                          color: p.text, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
