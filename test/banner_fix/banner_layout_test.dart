import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/promotion.dart';
import 'package:wex_app/features/promotions/promo_carousel.dart';
import 'package:wex_app/ui/promo_card.dart';

import '../support/harness.dart';

const _a = Promotion(
    id: 1,
    placement: 'home_hero',
    title: 'لابتوب يناسب شغلك',
    subtitle: 'وصف',
    ctaLabel: 'تصفّح');
const _b = Promotion(
    id: 2,
    placement: 'home_hero',
    title: 'عرض ثان',
    subtitle: 'ب',
    ctaLabel: 'اذهب',
    theme: PromoTheme.sun);
const _c = Promotion(
    id: 3,
    placement: 'home_hero',
    title: 'عرض ثالث',
    ctaLabel: 'اذهب',
    theme: PromoTheme.paper);
const _long = Promotion(
    id: 4,
    placement: 'home_hero',
    title:
        'عنوان طويل جدا جدا جدا لعرض خاص بأجهزة الحاسوب المحمولة المستوردة من أفضل الماركات',
    subtitle:
        'وصف طويل جدا جدا يمتد على عدة أسطر ليختبر أن النص لا يتجاوز سطرين أبدا ولا يلمس الزر',
    badgeText: 'جديد',
    ctaLabel: 'تسوق الآن');

const _widths = [320.0, 360.0, 412.0];

Future<void> _pump(WidgetTester t, double w, List<Promotion> list,
    {bool dataSaver = false}) async {
  t.view.physicalSize = Size(w, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = MemoryKeyValueStore();
  if (dataSaver) await store.write(LocalKeys.dataSaver, '1');
  await pumpScreen(
      t, const Scaffold(body: SingleChildScrollView(child: PromoCarousel())),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(store),
        promotionsProvider.overrideWith((ref, p) async => list),
      ]);
  await t.pump(const Duration(milliseconds: 100));
}

List<Rect> _cards(WidgetTester t) {
  final f = find.byType(PromoCard);
  return [for (var i = 0; i < f.evaluate().length; i++) t.getRect(f.at(i))];
}

/// Dots, ordered by their on-screen x from the right (first dot first).
List<Rect> _dots(WidgetTester t) {
  final f = find.descendant(
      of: find.byType(PromoCarousel), matching: find.byType(AnimatedContainer));
  final r = <Rect>[
    for (var i = 0; i < f.evaluate().length; i++)
      if (t.getSize(f.at(i)).height == 3) t.getRect(f.at(i))
  ];
  r.sort((a, b) => b.center.dx.compareTo(a.center.dx));
  return r;
}

Rect _cardOf(WidgetTester t, Promotion p) => t.getRect(
    find.ancestor(of: find.text(p.title), matching: find.byType(PromoCard)));

Future<void> _swipeNext(WidgetTester t, double w) async {
  await t.drag(find.byType(PageView), Offset(carouselPageWidth(w), 0));
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

void _noOverlap(List<Rect> r) {
  for (var i = 0; i < r.length; i++) {
    for (var j = i + 1; j < r.length; j++) {
      final x = r[i].intersect(r[j]);
      expect(x.width > 0.01 && x.height > 0.01, isFalse,
          reason: 'cards $i and $j intersect: ${r[i]} ${r[j]}');
    }
  }
}

void _dump(String tag, WidgetTester t) {
  // ignore: avoid_print
  print(
      '$tag: ${_cards(t).map((r) => '${r.left.toStringAsFixed(1)}..${r.right.toStringAsFixed(1)}').join(' | ')}');
}

void main() {
  for (final w in _widths) {
    for (final n in [1, 2, 3]) {
      final list = [_a, _b, _c].take(n).toList();
      testWidgets('W$w x $n banners: no overlap, margin, peek, dots',
          (t) async {
        await _pump(t, w, list);
        expect(t.takeException(), isNull);
        _dump('W$w n$n page0', t);
        _noOverlap(_cards(t));
        final first = _cardOf(t, _a);
        expect(w - first.right, closeTo(16, 0.6), reason: 'right margin');
        if (n == 1) {
          expect(first.left, closeTo(16, 0.6));
          expect(find.byType(PageView), findsNothing);
          expect(_cards(t).length, 1, reason: 'no neighbour peeking');
          return;
        }
        // next card peeks about 24 dp from the LEFT edge, 8 dp from the active card
        final second = _cards(t)[1];
        expect(second.right, closeTo(24, 1));
        expect(first.left - second.right, closeTo(8, 0.6));

        for (var k = 0; k < n; k++) {
          if (k > 0) await _swipeNext(t, w);
          _dump('W$w n$n page$k', t);
          _noOverlap(_cards(t));
          final active = _cardOf(t, list[k]);
          expect(w - active.right, closeTo(16, 0.6), reason: 'page $k margin');
          expect(active.left, greaterThanOrEqualTo(16 - 0.6));
          final dots = _dots(t);
          expect(dots.length, n);
          for (var i = 0; i < n; i++) {
            if (i == k) continue;
            expect(dots[k].width, greaterThan(dots[i].width),
                reason: 'dot $k long on page $k');
          }
          // first dot is the rightmost
          for (var i = 1; i < n; i++) {
            expect(dots[i].center.dx, lessThan(dots[i - 1].center.dx));
          }
        }
        await t.pumpWidget(const SizedBox());
      });
    }

    for (final scale in [1.0, 1.4]) {
      testWidgets('W$w long Arabic copy at text scale $scale: no overflow',
          (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearAllTestValues);
        await _pump(t, w, [_long, _a, _long]);
        expect(t.takeException(), isNull);
        await _swipeNext(t, w);
        await _swipeNext(t, w);
        expect(t.takeException(), isNull);
        final card = _cardOf(t, _long);
        final btn = t.getRect(find.text(_long.ctaLabel!).last);
        expect(card.bottom - (btn.center.dy + 20), greaterThanOrEqualTo(15.5));
        await t.pumpWidget(const SizedBox());
      });
    }

    testWidgets('W$w text-only banner height is its content, 132..200',
        (t) async {
      await _pump(t, w, [_a]);
      final h1 = t.getSize(find.byType(PromoCard)).height;
      expect(h1, inInclusiveRange(132, 200));
      await t.pumpWidget(const SizedBox());
      await _pump(t, w, [_long]);
      expect(t.takeException(), isNull);
      final h2 = t.getSize(find.byType(PromoCard)).height;
      expect(h2, inInclusiveRange(132, 200));
      expect(h2, greaterThan(h1));
      // title and button start-aligned (right edge in RTL), 16 dp text -> button
      final card = t.getRect(find.byType(PromoCard));
      final title = t.getRect(find.text(_long.title));
      final btn = t.getRect(find.text(_long.ctaLabel!));
      expect(card.right - title.right, closeTo(20, 0.6));
      expect(card.right - btn.right, closeTo(20 + 16, 0.6));
      final sub = t.getRect(find.text(_long.subtitle!));
      expect(btn.center.dy - 20 - sub.bottom, closeTo(16, 1.5));
      // no empty block under the button: only the 16 dp padding
      expect(card.bottom - (btn.center.dy + 20), closeTo(16, 1.5));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('W$w image banner is 2:1', (t) async {
      const img = Promotion(
          id: 7,
          placement: 'home_hero',
          title: 'صورة',
          ctaLabel: 'اذهب',
          layout: PromoLayout.image,
          imageUrl: 'http://127.0.0.1:1/x.jpg');
      await _pump(t, w, [img]);
      final r = t.getRect(find.byType(PromoCard));
      expect(r.height, closeTo(r.width / 2, 0.6));
      await t.pumpWidget(const SizedBox());
    });
  }

  group('autoplay', () {
    Future<void> secs(WidgetTester t, double s) =>
        t.pump(Duration(milliseconds: (s * 1000).round()));

    testWidgets('every 6 s; two banners stop on the last', (t) async {
      await _pump(t, 360, [_a, _b]);
      await secs(t, 5.5);
      expect(_cardOf(t, _a).right, closeTo(344, 1));
      await secs(t, 0.8);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(_cardOf(t, _b).right, closeTo(344, 1));
      await secs(t, 6.2);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(_cardOf(t, _b).right, closeTo(344, 1), reason: 'no wrap with two');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('three banners loop', (t) async {
      await _pump(t, 360, [_a, _b, _c]);
      for (var i = 0; i < 3; i++) {
        await secs(t, 6.1);
        await t.pumpAndSettle(const Duration(milliseconds: 100));
      }
      expect(_cardOf(t, _a).right, closeTo(344, 1));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('off with reduced motion', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await _pump(t, 360, [_a, _b, _c]);
      await secs(t, 13);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(_cardOf(t, _a).right, closeTo(344, 1));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('off with data saver', (t) async {
      await _pump(t, 360, [_a, _b, _c], dataSaver: true);
      expect(find.byType(PageView), findsOneWidget);
      await secs(t, 13);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(_cardOf(t, _a).right, closeTo(344, 1));
      await t.pumpWidget(const SizedBox());
    });
  });
}
