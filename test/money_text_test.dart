import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/ui/money_text.dart';

import 'support/harness.dart';

/// Pumps [child] on a 320dp phone at [scale] text scale in the Wex theme.
Future<void> _pump(WidgetTester t, Widget child, double scale,
    {Brightness brightness = Brightness.light}) async {
  t.view.physicalSize = const Size(320, 640);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  await pumpScreen(t, Scaffold(body: child), brightness: brightness);
}

void main() {
  const big = 99999999;

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('99,999,999 next to a 48px button at 320dp, scale $scale',
        (t) async {
      await _pump(
          t,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Text('الإجمالي'),
              const SizedBox(width: 8),
              MoneyText.large(big, flex: true),
              const SizedBox(width: 8),
              const SizedBox(width: 48, height: 48),
            ]),
          ),
          scale);
      expect(t.takeException(), isNull, reason: 'no overflow');
      // Never an ellipsis, always one line, currency present.
      final texts = t.widgetList<Text>(find.byType(Text)).toList();
      for (final w in texts) {
        expect(w.overflow, isNot(TextOverflow.ellipsis));
      }
      final money = find.byType(MoneyText);
      expect(money, findsOneWidget);
      final rich = t.widget<Text>(
          find.descendant(of: money, matching: find.byType(Text)));
      final plain = rich.textSpan!.toPlainText();
      expect(plain, contains('99,999,999'));
      expect(plain, contains('ج.س'));
      expect(rich.maxLines, 1);
      expect(rich.softWrap, isFalse);
      // The price fits inside the screen and is scaled, not cut: its box ends inside 320dp.
      final box = t.getRect(
          find.descendant(of: money, matching: find.byType(FittedBox)));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(320));
      // The painted text (after the FittedBox transform) lies inside the box: scaled, not cut.
      final painted =
          t.getRect(find.descendant(of: money, matching: find.byType(Text)));
      expect(painted.left, greaterThanOrEqualTo(box.left - 0.5));
      expect(painted.right, lessThanOrEqualTo(box.right + 0.5));
      expect(painted.right, lessThanOrEqualTo(320));
      // Effective font size of the amount stays at or above 12sp.
      final fitted = t.getSize(
          find.descendant(of: money, matching: find.byType(FittedBox)));
      final natural =
          t.getSize(find.descendant(of: money, matching: find.byType(Text)));
      final factor =
          natural.width > fitted.width ? fitted.width / natural.width : 1.0;
      final amountSp =
          ((rich.textSpan! as TextSpan).children!.first as TextSpan)
              .style!
              .fontSize!;
      expect(amountSp * scale * factor, greaterThanOrEqualTo(12),
          reason: 'scaled font $amountSp x $scale x $factor');
    });
  }

  testWidgets('dark mode renders the same text, no overflow', (t) async {
    await _pump(
        t,
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            MoneyText(big, flex: true),
            const SizedBox(width: 48, height: 48),
          ]),
        ),
        2.0,
        brightness: Brightness.dark);
    expect(t.takeException(), isNull);
    expect(find.textContaining('ج.س', findRichText: true), findsOneWidget);
  });

  testWidgets('MoneyRow keeps label and 8-digit money apart at scale 2.0',
      (t) async {
    await _pump(
        t,
        const Padding(
          padding: EdgeInsets.all(16),
          child: MoneyRow(label: 'المجموع الفرعي', value: MoneyText(big)),
        ),
        2.0);
    expect(t.takeException(), isNull);
    expect(
        find.textContaining('99,999,999', findRichText: true), findsOneWidget);
  });
}
