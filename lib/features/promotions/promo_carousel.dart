import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/network/data_saver.dart';
import '../../data/models/promotion.dart';
import '../../ui/promo_card.dart';
import 'promo_actions.dart';

/// Margin between the screen edge and the first card (start side, right in RTL).
const double kCarouselMargin = 16;

/// Gap between two cards.
const double kCarouselGap = 8;

/// Width of the next card that shows at the end edge (left in RTL).
const double kCarouselPeek = 24;

/// The pager is inset by margin - gap on the start side; every page then pads its card by [kCarouselGap]
/// on the start side, so the first card sits exactly on the margin and neighbours are a gap apart.
const double kCarouselInset = kCarouselMargin - kCarouselGap;

/// Pager width for a [screen]-wide carousel.
double carouselPagerWidth(double screen) => screen - kCarouselInset;

/// Card width: the pager minus both gaps and the peek of the next card.
double carouselCardWidth(double screen) =>
    carouselPagerWidth(screen) - 2 * kCarouselGap - kCarouselPeek;

/// A page is the card plus the gap on its start side.
double carouselPageWidth(double screen) =>
    carouselCardWidth(screen) + kCarouselGap;

double carouselViewport(double screen) =>
    carouselPageWidth(screen) / carouselPagerWidth(screen);

/// The home hero shows promotions only: the WhatsApp call-out lives in the store card, so a
/// WhatsApp-action promotion is dropped here. The server's order is kept (main promo first).
List<Promotion> homeHeroPromos(List<Promotion> all) => [
      for (final p in all)
        if (p.actionType != PromoAction.whatsapp) p
    ];

/// home_hero carousel: first card on the 16 dp margin and the next card peeking 24 dp at the end edge (the left in RTL), 6s autoplay that pauses on touch
/// and when the app is backgrounded and is off with reduced motion or data saver (loops only from 3 banners; two stop on the last),  segmented indicator. Nothing renders when there are no promos.
class PromoCarousel extends ConsumerStatefulWidget {
  final String placement;
  const PromoCarousel({super.key, this.placement = 'home_hero'});
  @override
  ConsumerState<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends ConsumerState<PromoCarousel>
    with WidgetsBindingObserver {
  PageController? _ctrl;
  double _fraction = 0;

  /// One controller per viewport fraction (the fraction depends on the screen width).
  PageController _controllerFor(double width) {
    final f = carouselViewport(width);
    if (_ctrl == null || (_fraction - f).abs() > 1e-6) {
      _ctrl?.dispose();
      _fraction = f;
      _ctrl = PageController(viewportFraction: f, initialPage: _index);
    }
    return _ctrl!;
  }

  Timer? _auto;
  Timer? _viewTimer;
  int _index = 0;
  bool _touching = false;
  bool _foreground = true;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auto = Timer.periodic(const Duration(seconds: 6), (_) => _next());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auto?.cancel();
    _viewTimer?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _foreground = state == AppLifecycleState.resumed;

  void _next() {
    if (!mounted ||
        _touching ||
        !_foreground ||
        _count < 2 ||
        _ctrl == null ||
        !_ctrl!.hasClients) {
      return;
    }
    if (MediaQuery.of(context).disableAnimations ||
        ref.read(dataSaverProvider)) {
      return;
    }
    // Two banners advance once to the last and stay; three or more loop.
    if (_count == 2 && _index >= 1) return;
    final n = (_index + 1) % _count;
    _ctrl!.animateToPage(n, duration: Motion.slow, curve: Curves.easeOutCubic);
  }

  void _scheduleView(Promotion p) {
    _viewTimer?.cancel();
    _viewTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) recordPromoView(ref, p);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataSaverProvider); // autoplay is off while data saver is on
    final async = ref.watch(promotionsProvider(widget.placement));
    return async.when(
      // While loading (or on error) nothing is reserved: no dead gap under the search field.
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (all) {
        final list =
            widget.placement == 'home_hero' ? homeHeroPromos(all) : all;
        if (list.isEmpty) return const SizedBox.shrink();
        _count = list.length;
        if (_index == 0) _scheduleView(list.first);
        if (list.length == 1) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: PromoCard(
                promo: list.first,
                onTap: () => handlePromoTap(context, ref, list.first)),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(children: [
            RepaintBoundary(
              child: LayoutBuilder(builder: (context, box) {
                final h = [
                  for (final p in list)
                    promoHeightFor(context, p, carouselCardWidth(box.maxWidth))
                ].reduce((a, b) => a > b ? a : b);
                return SizedBox(
                  height: h,
                  child: Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: kCarouselInset),
                    child: Listener(
                      onPointerDown: (_) => _touching = true,
                      onPointerUp: (_) => _touching = false,
                      onPointerCancel: (_) => _touching = false,
                      child: PageView.builder(
                        controller: _controllerFor(box.maxWidth),
                        padEnds: false,
                        itemCount: list.length,
                        onPageChanged: (i) {
                          setState(() => _index = i);
                          _scheduleView(list[i]);
                        },
                        itemBuilder: (_, i) {
                          final card = Padding(
                            padding: const EdgeInsetsDirectional.only(
                                start: kCarouselGap),
                            child: PromoCard(
                                promo: list[i],
                                fixedHeight: h,
                                peek: i != _index,
                                onTap: () =>
                                    handlePromoTap(context, ref, list[i])),
                          );
                          // The last page cannot scroll to the start edge, so while it arrives
                          // the whole row slides on until its card sits on the same 16 dp
                          // margin. Every page takes the same shift, so the previous card
                          // never ends up under the last one.
                          final ctrl = _controllerFor(box.maxWidth);
                          final dir =
                              Directionality.of(context) == TextDirection.rtl
                                  ? 1.0
                                  : -1.0;
                          return AnimatedBuilder(
                              animation: ctrl,
                              child: card,
                              builder: (_, child) {
                                final page = ctrl.hasClients &&
                                        ctrl.position.haveDimensions
                                    ? ctrl.page!
                                    : _index.toDouble();
                                final span = 2 - 1 / ctrl.viewportFraction;
                                final f = span <= 0
                                    ? 1.0
                                    : ((page - (list.length - 2)) / span)
                                        .clamp(0.0, 1.0);
                                return Transform.translate(
                                    offset: Offset(
                                        dir *
                                            (carouselPagerWidth(box.maxWidth) -
                                                carouselPageWidth(
                                                    box.maxWidth)) *
                                            f,
                                        0),
                                    child: child);
                              });
                        },
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < list.length; i++)
                AnimatedContainer(
                  duration: Motion.base,
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  height: 3,
                  width: i == _index ? 20 : 6,
                  decoration: BoxDecoration(
                      color: i == _index ? context.wex.text : context.wex.line,
                      borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ]),
        );
      },
    );
  }
}
