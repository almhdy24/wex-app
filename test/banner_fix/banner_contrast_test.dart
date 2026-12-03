import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/design/colors.g.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/ui/promo_card.dart';

double _lum(Color c) {
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final th in PromoTheme.values) {
    test('${th.name}: text, subtitle, button and badge are >= 4.5:1', () {
      final p = PromoPalette.of(th);
      // the ink banner paints a gradient: check both ends as well as the base
      final bgs = th == PromoTheme.ink
          ? [p.bg, WexColors.heroFrom, WexColors.heroTo]
          : [p.bg];
      for (final bg in bgs) {
        expect(contrast(p.fg, bg), greaterThanOrEqualTo(4.5), reason: 'title');
        expect(contrast(p.sub, bg), greaterThanOrEqualTo(4.5), reason: 'sub');
      }
      expect(contrast(p.ctaFg, p.ctaBg), greaterThanOrEqualTo(4.5));
      expect(contrast(p.badgeFg, p.badgeBg), greaterThanOrEqualTo(4.5));
    });
  }

  test('the light banner is a white card with a thin border', () {
    final p = PromoPalette.of(PromoTheme.paper);
    expect(p.bg, WexColors.surface);
    expect(p.border, isTrue);
  });
}
