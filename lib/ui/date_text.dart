import 'package:flutter/material.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/format/dates.dart';
import '../core/format/money.dart';

/// "26 نوفمبر 2026 · 11:09 م" (Africa/Khartoum). Bidi-isolated: the reading order never flips.
class DateText extends StatelessWidget {
  final DateTime utc;
  final TextStyle? style;
  const DateText(this.utc, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Text(formatDateTimeAr(utc),
      style: style ?? context.wex.bodyS,
      maxLines: 1,
      overflow: TextOverflow.ellipsis);
}

/// Order number: one line, LTR, never wraps, shrinks instead of truncating, shown once per card.
class OrderNo extends StatelessWidget {
  final String number;
  final TextStyle style;
  const OrderNo(this.number, {super.key, this.style = WexText.numeric});
  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(formatOrderNo(number),
              maxLines: 1, softWrap: false, style: style),
        ),
      );
}
