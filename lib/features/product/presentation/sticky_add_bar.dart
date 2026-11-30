import 'package:flutter/material.dart';

import '../../../core/design/colors.g.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../l10n/tr.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';

/// Minimum CTA width (dp); the price is dropped before the CTA gets narrower.
const double kCtaMinWidth = 160;

/// Sticky bottom bar of the product screen:
/// [48 px WhatsApp icon button][price, only once the main price scrolled out of view][CTA].
/// The CTA label is one line scaled down (never cut). Enabled = primary fill with its own
/// contrast text (ink on the light-blue primary in dark mode); disabled = surface2 fill with
/// muted text, visibly different from enabled in both modes.
class StickyAddBar extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VoidCallback? onWhatsApp;
  final int? price;
  final bool showPrice;
  final Key? ctaKey;
  const StickyAddBar({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.onWhatsApp,
    this.price,
    this.showPrice = false,
    this.ctaKey,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const gap = 12.0;
        final wa = onWhatsApp != null ? 48 + gap : 0.0;
        // Room left for a price once the CTA keeps its minimum width.
        final room = c.maxWidth - wa - kCtaMinWidth - gap;
        final withPrice = showPrice && price != null && room >= 88;
        return Row(children: [
          if (onWhatsApp != null) ...[
            IconSquareButton(
              icon: LucideIcons.messageCircle,
              semanticLabel: tr('product.ask'),
              size: 48,
              iconColor: WexColors.whatsapp,
              onPressed: onWhatsApp,
            ),
            const SizedBox(width: gap),
          ],
          if (withPrice) ...[
            Flexible(
                flex: 2,
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MoneyText(price!,
                        style: WexText.body
                            .copyWith(fontWeight: FontWeight.w700)))),
            const SizedBox(width: gap),
          ],
          Expanded(
            flex: 3,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: kCtaMinWidth),
              child: StickyCta(
                  key: ctaKey, label: label, icon: icon, onPressed: onPressed),
            ),
          ),
        ]);
      });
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
