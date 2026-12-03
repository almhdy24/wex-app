import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/design/colors.g.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/features/promotions/promo_carousel.dart';
import 'package:wex_app/ui/promo_card.dart';

import '../support/harness.dart';

const _main = Promotion(
    id: 1,
    placement: 'home_hero',
    title: 'لابتوب يناسب شغلك',
    subtitle: 'وصف قصير',
    ctaLabel: 'تصفّح');
const _wa = Promotion(
    id: 2,
    placement: 'home_hero',
    title: 'لم تجد ما تبحث عنه؟',
    subtitle: 'راسلنا على واتساب',
    ctaLabel: 'راسلنا الآن',
    actionType: PromoAction.whatsapp,
    theme: PromoTheme.paper);
const _third = Promotion(
    id: 3,
    placement: 'home_hero',
    title: 'عرض ثالث بعنوان طويل جدا جدا يمتد على سطرين كاملين في البطاقة',
    subtitle:
        'وصف أطول بقليل يمتد على سطرين أيضا ليصبح هذا البانر أطول من غيره',
    badgeText: 'جديد',
    ctaLabel: 'تسوق');
const _fourth =
    Promotion(id: 4, placement: 'home_hero', title: 'رابع', ctaLabel: 'اذهب');

Future<void> _pump(WidgetTester t, List<Promotion> list) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(
      t, const Scaffold(body: SingleChildScrollView(child: PromoCarousel())),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        promotionsProvider.overrideWith((ref, placement) async => list),
      ]);
  await t.pump(const Duration(milliseconds: 100));
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
}

void main() {
  testWidgets(
      'RTL: first card sits on the 16 dp margin, next card peeks from the left edge',
      (t) async {
    await _pump(t, [_main, _third, _fourth]);
    final cards = find.byType(PromoCard);
    final first = t.getRect(cards.at(0));
    expect(360 - first.right, closeTo(16, 0.6), reason: 'right margin');
    final second = t.getRect(cards.at(1));
    // the next card is the LEFT neighbour and shows 16..40 dp of itself at the left screen edge
    expect(second.right, lessThan(first.left));
    expect(second.right, inInclusiveRange(16, 40));
    expect(first.left - second.right, closeTo(8, 0.6), reason: 'gap');
    await _end(t);
  });

  testWidgets(
      'RTL: dragging toward the right advances to the left neighbour and the next card keeps the 16 dp margin',
      (t) async {
    await _pump(t, [_main, _third, _fourth]);
    await t.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    // page 1 is now the full (text) card, on the right margin; the first card went left
    final card = find.ancestor(
        of: find.text(_third.title), matching: find.byType(PromoCard));
    expect(card, findsOneWidget);
    expect(360 - t.getRect(card).right, closeTo(16, 0.6));
    await _end(t);
  });

  testWidgets('last page keeps the same 16 dp right margin', (t) async {
    await _pump(t, [_main, _third]);
    await t.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    final last = t.getRect(find.byType(PromoCard).last);
    expect(360 - last.right, closeTo(16, 0.6));
    await _end(t);
  });

  testWidgets('all banners share the tallest height', (t) async {
    await _pump(t, [_main, _third, _fourth]);
    final cards = find.byType(PromoCard);
    final hs = {
      for (var i = 0; i < cards.evaluate().length; i++)
        t.getSize(cards.at(i)).height
    };
    expect(hs.length, 1, reason: '$hs');
    await _end(t);
  });

  testWidgets('title and subtitle at the top, button 16 dp below the text',
      (t) async {
    await _pump(t, [_third, _main]);
    final card = t.getRect(find.byType(PromoCard).first);
    final sub = t.getRect(find.text(_third.subtitle!));
    final btn = t.getRect(find.text(_third.ctaLabel!));
    // the 40 dp button box is centred on its label
    final btnTop = btn.center.dy - 20;
    expect(btnTop - sub.bottom, closeTo(16, 1.5));
    expect(card.bottom - (btn.center.dy + 20), greaterThanOrEqualTo(16));
    // short banner: its button follows the text (not pinned to the bottom)
    await t.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    final short = find.byType(PromoCard).last;
    final shortCard = t.getRect(short);
    final shortSub = t.getRect(find.text(_main.subtitle!));
    final shortBtn = t.getRect(find.text(_main.ctaLabel!));
    expect(shortBtn.center.dy - 20 - shortSub.bottom, closeTo(16, 1.5));
    expect(
        shortCard.height, greaterThan(shortBtn.center.dy + 20 - shortCard.top));
    await _end(t);
  });

  testWidgets(
      'the WhatsApp banner is not in the home carousel; the main banner is first',
      (t) async {
    await _pump(t, [_main, _wa, _third]);
    // three promos minus WhatsApp = two cards, the main one first (at the right margin)
    expect(find.text(_wa.title), findsNothing);
    expect(find.text(_main.title), findsOneWidget);
    expect(
        360 - t.getRect(find.byType(PromoCard).first).right, closeTo(16, 0.6));
    await t.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    await t.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text(_wa.title), findsNothing);
    expect(find.text(_third.title), findsOneWidget);
    // [main, wa] collapses to the single main banner (no carousel)
    await _end(t);
    await _pump(t, [_main, _wa]);
    expect(find.byType(PageView), findsNothing);
    expect(find.text(_main.title), findsOneWidget);
    await _end(t);
  });

  testWidgets('a lone WhatsApp banner leaves no carousel at all', (t) async {
    await _pump(t, [_wa]);
    expect(find.byType(PromoCard), findsNothing);
    await _end(t);
  });

  testWidgets(
      'paper theme is a white card with a thin border, not the grey sunken one',
      (t) async {
    await pumpScreen(
        t,
        Scaffold(
            body: PromoCard(
                promo: const Promotion(
                    id: 9,
                    placement: 'x',
                    title: 't',
                    ctaLabel: 'c',
                    theme: PromoTheme.paper),
                onTap: () {})),
        overrides: [
          authControllerProvider.overrideWith((ref) => FakeAuth()),
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        ]);
    final m = t.widget<Material>(find
        .descendant(of: find.byType(PromoCard), matching: find.byType(Material))
        .first);
    expect(m.color, isNot(WexColors.sunken));
    expect(m.color, WexColors.surface);
  });
}
