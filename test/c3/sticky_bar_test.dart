import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/features/product/domain/product_share.dart';
import 'package:wex_app/features/product/presentation/sticky_add_bar.dart';
import 'package:wex_app/ui/icons.dart';
import 'package:wex_app/ui/money_text.dart';

import '../support/harness.dart';
import 'product_harness.dart';

Future<({Rect cta, Rect price, Rect? wa})> _measure(WidgetTester t,
    {required int price, required bool whatsapp, double w = 360}) async {
  t.view.physicalSize = Size(w, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(
    t,
    Scaffold(
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: StickyAddBar(
          label: 'أضف إلى السلة',
          icon: LucideIcons.shoppingBag,
          onPressed: () {},
          onWhatsApp: whatsapp ? () {} : null,
          price: price,
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 100));
  expect(t.takeException(), isNull);
  return (
    cta: t.getRect(find.byType(StickyCta)),
    price: t.getRect(find.byType(MoneyText)),
    wa: whatsapp ? t.getRect(find.byIcon(LucideIcons.messageCircle)) : null,
  );
}

void main() {
  for (final whatsapp in [true, false]) {
    for (final w in [320.0, 360.0, 412.0]) {
      testWidgets(
          'short and long prices give the same CTA, price slot and WhatsApp offsets (whatsapp=$whatsapp, ${w.round()} dp)',
          (t) async {
        final short = await _measure(t, price: 950, whatsapp: whatsapp, w: w);
        await t.pumpWidget(const SizedBox());
        final long =
            await _measure(t, price: 99999999, whatsapp: whatsapp, w: w);
        expect(long.cta, short.cta, reason: 'CTA rect');
        // the price hugs the start edge (right in RTL) of its fixed slot
        expect(long.price.right, short.price.right, reason: 'price start edge');
        expect(long.price.centerLeft.dy, short.price.centerLeft.dy);
        expect(long.wa, short.wa);
      });
    }
  }

  testWidgets('layout order: WhatsApp 48 dp, price, then the CTA (RTL)',
      (t) async {
    final m = await _measure(t, price: 1474400, whatsapp: true);
    final btn = t.getRect(find
        .ancestor(
            of: find.byIcon(LucideIcons.messageCircle),
            matching: find.byType(SizedBox))
        .first);
    expect(btn.width, 48);
    expect(btn.height, 48);
    // RTL: WhatsApp at the start (right), price next, CTA at the end (left)
    expect(btn.left, greaterThan(m.price.right));
    expect(m.price.left, greaterThan(m.cta.right));
    // the price is always there and small
    final money = t.widget<MoneyText>(find.byType(MoneyText));
    expect(money.style.fontSize, lessThanOrEqualTo(15));
  });

  testWidgets('WhatsApp button label is "اسأل عن الجهاز"', (t) async {
    await _measure(t, price: 1000, whatsapp: true);
    expect(find.bySemanticsLabel('اسأل عن الجهاز'), findsOneWidget);
  });

  group('product screen', () {
    testWidgets('WhatsApp button with a number; hidden without one', (t) async {
      await pumpDetail(t, testProduct());
      expect(find.byIcon(LucideIcons.messageCircle), findsOneWidget);
      expect(find.bySemanticsLabel('اسأل عن الجهاز'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await pumpDetail(t, testProduct(), shop: testShop(whatsapp: ''));
      expect(find.byIcon(LucideIcons.messageCircle), findsNothing);
      expect(find.bySemanticsLabel('اسأل عن الجهاز'), findsNothing);
    });

    testWidgets(
        'the bar shows the price from the first frame (no scroll needed)',
        (t) async {
      await pumpDetail(t, testProduct(price: 1474400));
      final bar = find.byType(StickyAddBar);
      expect(find.descendant(of: bar, matching: find.byType(MoneyText)),
          findsOneWidget);
    });
  });

  test('inquiry message carries the product name and its link', () {
    final text = productInquiryText('HP Probook 440 G7', 'hp-440',
        origin: 'https://wex.example');
    expect(text, contains('HP Probook 440 G7'));
    expect(text, contains('https://wex.example/products/hp-440'));
    expect(text.split('\n').last, 'https://wex.example/products/hp-440');
  });
}
