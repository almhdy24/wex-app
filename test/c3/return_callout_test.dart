import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/ui/icons.dart';

import 'product_harness.dart';

double _ratio(Color a, Color b) {
  final l1 = math.max(a.computeLuminance(), b.computeLuminance());
  final l2 = math.min(a.computeLuminance(), b.computeLuminance());
  return (l1 + 0.05) / (l2 + 0.05);
}

void main() {
  const callout = ValueKey('return-callout');

  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets(
        'ONE callout with both notes, shield icon, 14 sp, strong text (${b.name})',
        (t) async {
      await pumpDetail(t, testProduct(), brightness: b);
      final box = find.byKey(callout);
      expect(box, findsOneWidget);
      final ret = find.descendant(of: box, matching: find.text(Ar.returnNote));
      final sale = find.descendant(of: box, matching: find.text(Ar.saleNote));
      expect(ret, findsOneWidget);
      expect(sale, findsOneWidget);
      // exact owner texts, each once on the page (no second grey paragraph)
      expect(find.text(Ar.returnNote), findsOneWidget);
      expect(find.text(Ar.saleNote), findsOneWidget);
      expect(
          find.descendant(
              of: box, matching: find.byIcon(LucideIcons.shieldCheck)),
          findsOneWidget);
      final fill =
          (t.widget<Container>(box).decoration! as BoxDecoration).color!;
      for (final f in [ret, sale]) {
        final style = t.widget<Text>(f).style!;
        expect(style.fontSize, greaterThanOrEqualTo(14));
        expect(_ratio(style.color!, fill), greaterThanOrEqualTo(7),
            reason: 'strong text colour');
      }
      // a brand tint, not the page background
      expect(fill, isNot(const Color(0x00000000)));
    });
  }

  testWidgets(
      'two lines in order: return rule, then the sale note, inside one card',
      (t) async {
    await pumpDetail(t, testProduct());
    final ret = t.getRect(find.text(Ar.returnNote));
    final sale = t.getRect(find.text(Ar.saleNote));
    final card = t.getRect(find.byKey(callout));
    expect(sale.top, greaterThan(ret.bottom));
    expect(card.contains(ret.topLeft), isTrue);
    expect(card.contains(sale.bottomRight), isTrue);
  });

  testWidgets('the callout sits directly under the pickup heading', (t) async {
    await pumpDetail(t, testProduct());
    final heading = t.getRect(find.text(Ar.sectionPickup));
    final card = t.getRect(find.byKey(callout));
    expect(card.top - heading.bottom, inInclusiveRange(0, 12));
  });

  testWidgets('long notes wrap inside the card at 320 dp and 1.3x text',
      (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await pumpDetail(t, testProduct(), w: 320);
    expect(t.takeException(), isNull);
    final card = t.getRect(find.byKey(callout));
    expect(card.right, lessThanOrEqualTo(320));
    expect(
        t.getRect(find.text(Ar.saleNote)).right, lessThanOrEqualTo(card.right));
  });
}
