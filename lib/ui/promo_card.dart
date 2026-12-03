import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth/auth_controller.dart';
import '../core/design/colors.g.dart';
import '../core/design/spacing.dart';
import '../core/design/typography.dart';
import '../core/format/dates.dart';
import '../data/models/promotion.dart';
import 'gradients.dart';

/// Hero image templates keep a 2:1 box (width : height).
const double kPromoImageAspect = 2;

/// Text-only template: content height, never below [kPromoTextMin] nor (at 1x text) above
/// [kPromoTextMax].
const double kPromoTextMin = 132;
const double kPromoTextMax = 200;

const double kPromoTopPad = 16;
const double kPromoBottomPad = 16;
const double kPromoSidePad = 20;
const double kPromoButtonHeight = 40;

/// Space between the text block and the button (the button follows the text, it is not pinned down).
const double kPromoButtonGap = 16;

TextStyle get _titleStyle => WexText.titleL.copyWith(height: 28 / 22);
TextStyle get _subStyle => WexText.bodyS;
TextStyle get _badgeStyle =>
    WexText.label.copyWith(fontSize: 11, fontWeight: FontWeight.w600);

double _textHeight(BuildContext context, String text, TextStyle style,
    double width, int maxLines) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: width < 1 ? 1 : width);
  final h = tp.height;
  tp.dispose();
  return h;
}

bool _hasImage(Promotion p) =>
    p.imageUrl != null && p.layout != PromoLayout.text;

/// Height of the copy for [p] in a card [width] dp wide, with the subtitle limited to [subLines].
double _contentHeight(
    BuildContext context, Promotion p, double width, int subLines) {
  final fraction = p.layout == PromoLayout.split && _hasImage(p) ? 0.6 : 1.0;
  final w = width * fraction - 2 * kPromoSidePad;
  var h = kPromoTopPad + kPromoBottomPad;
  if (p.badgeText != null) {
    h += _textHeight(context, p.badgeText!, _badgeStyle, w, 1) + 4 + 8;
  }
  h += _textHeight(context, p.title, _titleStyle, w, 2);
  if (p.subtitle != null) {
    h += 4 + _textHeight(context, p.subtitle!, _subStyle, w, subLines);
  }
  if (p.ctaLabel != null) h += kPromoButtonGap + kPromoButtonHeight;
  return h;
}

/// Banner geometry for [p] at [width]: the card height and how many subtitle lines fit.
/// Text-only: exactly the content (132..200 dp at 1x text; the subtitle drops to one line when
/// two would pass 200). Image / split: 2:1 of the width, taller only when the copy needs it.
({double height, int subLines}) promoMetrics(
    BuildContext context, Promotion p, double width) {
  final s = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
  final cap = kPromoTextMax * s;
  var lines = 2;
  var content = _contentHeight(context, p, width, lines);
  if (content > cap && p.subtitle != null) {
    lines = 1;
    content = _contentHeight(context, p, width, lines);
  }
  final h = _hasImage(p)
      ? (width / kPromoImageAspect > content
          ? width / kPromoImageAspect
          : content)
      : (content < kPromoTextMin ? kPromoTextMin : content);
  return (height: h, subLines: lines);
}

/// Banner height for [p] at [width].
double promoHeightFor(BuildContext context, Promotion p, double width) =>
    promoMetrics(context, p, width).height;

/// The four banner colour sets, defined once and used by every banner surface:
/// dark ink gradient, navy, gold, and a white card with a thin border.
class PromoPalette {
  final Color bg;
  final Color fg;
  final Color sub;
  final Color ctaBg;
  final Color ctaFg;
  final Color badgeBg;
  final Color badgeFg;
  final bool border;
  const PromoPalette(
      {required this.bg,
      required this.fg,
      required this.sub,
      required this.ctaBg,
      required this.ctaFg,
      required this.badgeBg,
      required this.badgeFg,
      required this.border});

  static const ink = PromoPalette(
      bg: WexColors.ink900,
      fg: WexColors.surface,
      sub: WexColors.onInkMuted,
      ctaBg: WexColors.sun500,
      ctaFg: WexColors.ink900,
      badgeBg: WexColors.sun500,
      badgeFg: WexColors.ink900,
      border: false);
  static const navy = PromoPalette(
      bg: WexColors.navy700,
      fg: WexColors.surface,
      sub: WexColors.navy100,
      ctaBg: WexColors.surface,
      ctaFg: WexColors.ink900,
      badgeBg: WexColors.sun500,
      badgeFg: WexColors.ink900,
      border: false);
  static const sun = PromoPalette(
      bg: WexColors.sun500,
      fg: WexColors.ink900,
      sub: WexColors.ink800,
      ctaBg: WexColors.ink900,
      ctaFg: WexColors.surface,
      badgeBg: WexColors.ink800,
      badgeFg: WexColors.surface,
      border: false);
  static const paper = PromoPalette(
      bg: WexColors.surface,
      fg: WexColors.ink900,
      sub: WexColors.muted,
      ctaBg: WexColors.navy600,
      ctaFg: WexColors.surface,
      badgeBg: WexColors.sun500,
      badgeFg: WexColors.ink900,
      border: true);

  static PromoPalette of(PromoTheme t) => switch (t) {
        PromoTheme.ink => ink,
        PromoTheme.navy => navy,
        PromoTheme.sun => sun,
        PromoTheme.paper => paper,
      };
}

/// Banner: 172px (2:1 at 360), radius 20, padding 20. Themes: ink | navy | sun | paper.
/// Layouts: text | image (scrim on the text side) | split (text 60% / image 40%).
class PromoCard extends ConsumerStatefulWidget {
  final Promotion promo;
  final VoidCallback onTap;

  /// Fixed height in dp; null = the template's own height ([promoMetrics]).
  final double? height;

  /// Height shared by every page of the carousel (the tallest banner's). Wins over [height].
  final double? fixedHeight;

  /// Neighbour slide peeking at the edge of the carousel: colour / image only, no text.
  final bool peek;
  const PromoCard(
      {super.key,
      required this.promo,
      required this.onTap,
      this.height,
      this.fixedHeight,
      this.peek = false});
  @override
  ConsumerState<PromoCard> createState() => _PromoCardState();
}

class _PromoCardState extends ConsumerState<PromoCard> {
  Timer? _tick;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    final end = widget.promo.endsAt;
    if (widget.promo.showCountdown && end != null) {
      _left = ref.read(serverTimeApiProvider).serverTime.secondsUntil(end);
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _left =
            ref.read(serverTimeApiProvider).serverTime.secondsUntil(end));
        if (_left <= 0) _tick?.cancel();
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  PromoPalette get _c => PromoPalette.of(widget.promo.theme);

  @override
  Widget build(BuildContext context) {
    final p = widget.promo;
    final c = _c;
    final hasImage = _hasImage(p);
    final textFraction = p.layout == PromoLayout.split && hasImage ? 0.6 : 1.0;

    Widget textFor(int subLines) => Padding(
          padding: const EdgeInsets.fromLTRB(
              kPromoSidePad, kPromoTopPad, kPromoSidePad, kPromoBottomPad),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.badgeText != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: c.badgeBg,
                    borderRadius: BorderRadius.circular(Radii.tag)),
                child: Text(p.badgeText!,
                    style: _badgeStyle.copyWith(color: c.badgeFg)),
              ),
            if (p.badgeText != null) const SizedBox(height: 8),
            Text(p.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _titleStyle.copyWith(color: c.fg)),
            if (p.subtitle != null) ...[
              const SizedBox(height: 4),
              Text(p.subtitle!,
                  maxLines: subLines,
                  overflow: TextOverflow.ellipsis,
                  style: _subStyle.copyWith(color: c.sub)),
            ],
            if (p.ctaLabel != null) const SizedBox(height: kPromoButtonGap),
            Row(children: [
              if (p.ctaLabel != null)
                Container(
                  height: kPromoButtonHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: c.ctaBg,
                      borderRadius: BorderRadius.circular(Radii.control)),
                  child: Text(p.ctaLabel!,
                      style: WexText.body.copyWith(
                          color: c.ctaFg, fontWeight: FontWeight.w600)),
                ),
              if (p.showCountdown && p.endsAt != null && _left > 0) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                        'ينتهي بعد ${formatCountdown(Duration(seconds: _left), alwaysHours: true)}',
                        maxLines: 1,
                        style: WexText.label.copyWith(
                            color: c.sub,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ),
                ),
              ],
            ]),
          ]),
        );

    return Semantics(
      button: true,
      excludeSemantics: widget.peek,
      label: widget.peek
          ? ''
          : [p.title, if (p.subtitle != null) p.subtitle!].join('، '),
      child: Material(
        color: c.bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: c.border
              ? const BorderSide(color: WexColors.line)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: LayoutBuilder(builder: (context, box) {
            final m = promoMetrics(context, p, box.maxWidth);
            final text = textFor(m.subLines);
            return SizedBox(
              height: widget.fixedHeight ?? widget.height ?? m.height,
              child: Stack(children: [
                if (p.theme == PromoTheme.ink)
                  const Positioned.fill(
                      child: DecoratedBox(
                          decoration: BoxDecoration(gradient: Gradients.hero))),
                if (hasImage && p.layout == PromoLayout.image) ...[
                  Positioned.fill(
                    child: CachedNetworkImage(
                        imageUrl: p.imageUrl!,
                        fit: BoxFit.cover,
                        memCacheWidth: 900,
                        fadeInDuration: Motion.base),
                  ),
                  // Scrim only on the text side (solid, no gradient).
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    start: 0,
                    width: box.maxWidth * 0.65,
                    child: ColoredBox(
                        color: WexColors.ink900.withValues(alpha: 0.4)),
                  ),
                ],
                if (hasImage && p.layout == PromoLayout.split)
                  PositionedDirectional(
                    top: 12,
                    bottom: 12,
                    end: 12,
                    width: box.maxWidth * 0.34,
                    child: CachedNetworkImage(
                        imageUrl: p.imageUrl!,
                        fit: BoxFit.contain,
                        memCacheWidth: 500,
                        fadeInDuration: Motion.base),
                  ),
                if (!widget.peek)
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: textFraction,
                      child: text,
                    ),
                  ),
              ]),
            );
          }),
        ),
      ),
    );
  }
}

/// 72px compact promo row (cart_promo).
class PromoCompact extends StatelessWidget {
  final Promotion promo;
  final VoidCallback onTap;
  const PromoCompact({super.key, required this.promo, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final pal = PromoPalette.of(promo.theme);
    final bg = pal.bg;
    final fg = pal.fg;
    return Semantics(
      button: true,
      label: promo.title,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: pal.border
              ? const BorderSide(color: WexColors.line)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(promo.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WexText.body.copyWith(
                              color: fg, fontWeight: FontWeight.w600)),
                      if (promo.subtitle != null)
                        Text(promo.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WexText.bodyS
                                .copyWith(color: fg.withValues(alpha: 0.8))),
                    ]),
              ),
              if (promo.ctaLabel != null) ...[
                const SizedBox(width: 12),
                Text(promo.ctaLabel!,
                    style: WexText.body
                        .copyWith(color: fg, fontWeight: FontWeight.w600)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
