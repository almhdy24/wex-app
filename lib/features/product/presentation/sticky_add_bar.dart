import 'package:flutter/material.dart';

import '../../../core/design/colors.g.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../l10n/tr.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';

/// Width of the price slot (dp). The price scales down inside it, so a long price never moves
/// the other controls.
const double kPriceSlotWidth = 92;

/// Sticky bottom bar of the product screen, one fixed layout:
/// [48 dp WhatsApp button (only with a shop number)][price, small][CTA].
/// Nothing depends on the length of the price or on the scroll position: the price slot has a fixed
/// width (the price scales down inside it) and the CTA takes the rest. The CTA label is one line
/// scaled down (never cut). Enabled = primary fill with its own contrast text; disabled = surface2
/// fill with muted text, visibly different from enabled in both modes.
class StickyAddBar extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VoidCallback? onWhatsApp;
  final int price;
  final Key? ctaKey;
  const StickyAddBar({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.onWhatsApp,
    required this.price,
    this.ctaKey,
  });

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    return Row(children: [
      if (onWhatsApp != null) ...[
        IconSquareButton(
          icon: LucideIcons.messageCircle,
          semanticLabel: tr('product.askDevice'),
          size: 48,
          iconColor: WexColors.whatsapp,
          onPressed: onWhatsApp,
        ),
        const SizedBox(width: gap),
      ],
      SizedBox(
        width: kPriceSlotWidth,
        child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MoneyText(price,
                style: WexText.priceM.copyWith(fontSize: 14, height: 20 / 14))),
      ),
      const SizedBox(width: gap),
      Expanded(
        child: StickyCta(
            key: ctaKey, label: label, icon: icon, onPressed: onPressed),
      ),
    ]);
  }
}

/// The CTA button itself: 52 px, label scaled to fit on one line.
class StickyCta extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const StickyCta(
      {super.key, required this.label, this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    final enabled = onPressed != null;
    final fg = enabled ? p.onPrimary : p.muted;
    return SizedBox(
      height: 52,
      child: Material(
        color: enabled ? p.primary : p.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          side: enabled ? BorderSide.none : BorderSide(color: p.line),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.control)),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Text(label,
                      maxLines: 1,
                      softWrap: false,
                      style: WexText.body
                          .copyWith(color: fg, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
