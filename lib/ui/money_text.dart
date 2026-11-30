import 'package:flutter/material.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/format/money.dart';

/// Smallest font size (sp) money is ever drawn at by its own styling.
const double kMoneyMinSp = 12;

/// The one money widget: integer SDG grouped with commas, "ج.س" after the number, the digits
/// bidi-isolated, one line, never wrapped and NEVER ellipsised. When the slot is narrower than
/// the text (large text scale, 8-digit totals) the whole price scales down instead of being
/// cut. In a Row put it in a Flexible/Expanded so it receives the remaining width.
class MoneyText extends StatelessWidget {
  final int value;
  final TextStyle style;
  final bool strike;
  final Color? color;

  /// Inside a Row: wraps the price in a Flexible aligned to the end, so it takes the remaining
  /// width and scales down there instead of overflowing next to a button or label.
  final bool flex;
  const MoneyText(this.value,
      {super.key,
      this.style = WexText.priceM,
      this.strike = false,
      this.color,
      this.flex = false});

  /// Large price (26/32).
  const MoneyText.large(this.value,
      {super.key, this.strike = false, this.color, this.flex = false})
      : style = WexText.priceL;

  /// Text shown (also used for semantics): "1,474,400 ج.س".
  String get text => formatMoney(value);

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 16;
    final amount = style.copyWith(
      fontSize: size < kMoneyMinSp ? kMoneyMinSp : size,
      color: color ?? style.color,
      decoration: strike ? TextDecoration.lineThrough : null,
      decorationColor: context.wex.muted,
    );
    final unitSize = size * 0.75;
    final unit = amount.copyWith(
      fontSize: unitSize < kMoneyMinSp ? kMoneyMinSp : unitSize,
      fontWeight: FontWeight.w500,
      color: color ?? context.wex.muted,
      fontFeatures: const [],
    );
    final fitted = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
              text: isolate('${value < 0 ? '−' : ''}${formatAmount(value)}'),
              style: amount),
          TextSpan(text: ' $currencyUnit', style: unit),
        ]),
        softWrap: false,
        maxLines: 1,
        overflow: TextOverflow.clip,
      ),
    );
    if (!flex) return fitted;
    return Flexible(
        child: Align(alignment: AlignmentDirectional.centerEnd, child: fitted));
  }
}

/// Label at the start, money at the end of one row. The money gets at most 60% of the row
/// width and scales down inside it; the label takes the rest (and may wrap to two lines).
class MoneyRow extends StatelessWidget {
  final String label;
  final TextStyle? labelStyle;
  final Widget value;
  const MoneyRow(
      {super.key, required this.label, required this.value, this.labelStyle});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Row(children: [
          Expanded(
              child: Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.clip,
                  style: labelStyle ?? WexText.body)),
          const SizedBox(width: 12),
          ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: c.maxWidth.isFinite ? c.maxWidth * 0.6 : 400),
              child: value),
        ]),
      );
}
