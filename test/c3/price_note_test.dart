import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/ui/money_text.dart';

import 'product_harness.dart';

const _note = 'السعر قابل للتغيير حتى إتمام الطلب.';

double _lum(Color c) => c.computeLuminance();
double _ratio(Color a, Color b) {
  final l1 = math.max(_lum(a), _lum(b)), l2 = math.min(_lum(a), _lum(b));
  return (l1 + 0.05) / (l2 + 0.05);
}

void main() {
  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets(
        'short price note under the price, 14 sp, contrast >= 4.5 (${b.name})',
        (t) async {
      await pumpDetail(t, testProduct(), brightness: b);
      final note = find.text(_note);
      expect(note, findsOneWidget);
      final w = t.widget<Text>(note);
      expect(w.style!.fontSize, greaterThanOrEqualTo(14));
      final bg = buildWexTheme(brightness: b).scaffoldBackgroundColor;
      expect(_ratio(w.style!.color!, bg), greaterThanOrEqualTo(4.5));
      // one line, directly under the price
      expect(t.getSize(note).height, lessThanOrEqualTo(24));
      final price = t.getRect(find.byType(MoneyText).first);
      expect(t.getRect(note).top - price.bottom, inInclusiveRange(0, 12));
    });
  }

  testWidgets('the 4-hour lock is not explained in the price area', (t) async {
    await pumpDetail(t, testProduct());
    expect(find.textContaining('ثم يُثبَّت'), findsNothing);
    expect(find.textContaining('ساعات'), findsNothing);
    // the how-to step about the lock window stays
    expect(
        find.text('حوّل المبلغ كاملًا خلال مدة تثبيت السعر.'), findsOneWidget);
  });
}
