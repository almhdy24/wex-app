import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/auth/auth_controller.dart' show serverTimeApiProvider;
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/design/typography.dart';
import '../../core/format/plural.dart';
import '../../core/strings.dart';
import '../../core/widgets/stale_note.dart';
import '../../data/models/product.dart';
import '../../data/repositories/product_repository.dart';
import '../../l10n/tr.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/brand_logo.dart';
import '../../ui/cart_action.dart';
import '../../ui/icons.dart';
import '../../ui/notif_action.dart';
import '../../ui/section_header.dart';
import '../../ui/skeleton.dart';
import '../../ui/states.dart';
import '../product/presentation/product_widgets.dart';
import '../promotions/promo_actions.dart';
import '../promotions/promo_carousel.dart';
import 'product_rail.dart';
import 'store_card.dart';
import 'trust_strip.dart';

final featuredProvider = FutureProvider.autoDispose((ref) => ref
    .read(productRepositoryProvider)
    .list(const ProductQuery(sort: 'newest', perPage: 8)));

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(shopProvider).valueOrNull;
    final featured = ref.watch(featuredProvider);
    final deals =
        ref.watch(dealsProvider).valueOrNull ?? const <ProductListItem>[];
    final counts =
        ref.watch(categoryCountsProvider).valueOrNull ?? const <String, int>{};

    return AppScaffold(
      body: RefreshIndicator(
        color: context.wex.primary,
        onRefresh: () async {
          // Pull-to-refresh asks the network, not the stale-while-revalidate copy.
          ref.read(serverTimeApiProvider).cache.clear();
          ref.invalidate(shopProvider);
          ref.invalidate(featuredProvider);
          ref.invalidate(dealsProvider);
          ref.invalidate(promotionsProvider('home_hero'));
          ref.invalidate(promotionsProvider('home_strip'));
        },
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: AppScaffold.listPadding(context, horizontal: 0, extra: 32),
            children: [
              // Top bar
              const SizedBox(
                height: 56,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: 16, end: 4),
                  child: Row(children: [
                    Expanded(
                        child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: BrandLockup())),
                    NotifAction(),
                    CartAction()
                  ]),
                ),
              ),
              // Search
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Hero(
                  tag: 'search-field',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.control),
                      onTap: () => context.go('/catalog?focus=1'),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: context.wex.surface,
                          borderRadius: BorderRadius.circular(Radii.control),
                          border: Border.all(color: context.wex.line),
                        ),
                        child: Row(children: [
                          Icon(LucideIcons.search,
                              size: 20, color: context.wex.muted),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(tr('home.search.hint'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: WexText.body)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              const StaleNote(),
              const _Strip(),
              // Promo hero: only when active promotions exist (renders nothing otherwise).
              const PromoCarousel(),
              // Categories: only those with a published product; hidden when fewer than two.
              _Categories(counts: counts),
              // Trust strip from /app-config trust_points; hidden when the server sends none.
              const TrustStrip(),
              // Latest
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SectionHeader(Ar.homeLatest,
                    onSeeAll: () => context.go('/catalog')),
              ),
              const SizedBox(height: 4),
              featured.when(
                loading: () => const SkeletonScope(child: _RailSkeleton()),
                error: (e, _) => InlineRetry(
                    message: 'تعذّر تحميل الأجهزة.',
                    onRetry: () => ref.invalidate(featuredProvider)),
                data: (page) => page.items.isEmpty
                    ? const EmptyState(
                        icon: LucideIcons.packageOpen,
                        title: 'لا توجد أجهزة معروضة الآن',
                        body: 'لا توجد أجهزة معروضة الآن. عد لاحقًا.')
                    : HomeProductRail(items: page.items, gridWhenFew: true),
              ),
              if (deals.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SectionHeader('عروض بأسعار مخفّضة')),
                const SizedBox(height: 4),
                HomeProductRail(items: deals),
              ],
              // Recently viewed: never repeats the new arrivals above, needs two left.
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: RecentlyViewedRail(
                      topGap: 24,
                      minItems: 2,
                      excludeIds: {
                        for (final p in featured.valueOrNull?.items ??
                            const <ProductListItem>[])
                          p.id
                      })),
              // The store card is last and the only WhatsApp entry on the home screen.
              if (shop != null) ...[
                const SizedBox(height: 24),
                StoreCard(shop: shop)
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// home_strip announcement (36px). Hidden when no active promo.
class _Strip extends ConsumerWidget {
  const _Strip();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list =
        ref.watch(promotionsProvider('home_strip')).valueOrNull ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    final p = list.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: context.wex.accentSoft,
        borderRadius: BorderRadius.circular(Radii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.control),
          onTap: () => handlePromoTap(context, ref, p),
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(
                    child: Text(p.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WexText.bodyS.copyWith(
                            color: context.wex.accentInk,
                            fontWeight: FontWeight.w500))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Categories extends StatelessWidget {
  final Map<String, int> counts;
  const _Categories({required this.counts});

  @override
  Widget build(BuildContext context) {
    final cells = <_CategoryCell>[
      if ((counts['laptop'] ?? 0) >= 1)
        _CategoryCell(
            LucideIcons.laptop,
            'لابتوب',
            devicesLabel(counts['laptop']!),
            () => context.go('/catalog?type=laptop')),
      if ((counts['phone'] ?? 0) >= 1)
        _CategoryCell(
            LucideIcons.smartphone,
            'هواتف',
            devicesLabel(counts['phone']!),
            () => context.go('/catalog?type=phone')),
      if ((counts['accessory'] ?? 0) >= 1)
        _CategoryCell(
            LucideIcons.headphones,
            'ملحقات',
            piecesLabel(counts['accessory']!),
            () => context.go('/catalog?type=accessory')),
    ];
    if (cells.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(Ar.homeCategories, style: WexText.titleM)),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              cells[i],
            ],
          ]),
        ),
      ]),
    );
  }
}

class _CategoryCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String count;
  final VoidCallback onTap;
  const _CategoryCell(this.icon, this.label, this.count, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: '$label، $count',
          excludeSemantics: true,
          child: Material(
            color: context.wex.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
                side: BorderSide(color: context.wex.line)),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.card),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 88),
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 28, color: context.wex.text),
                      const SizedBox(height: 8),
                      Text(label,
                          textAlign: TextAlign.center,
                          style: WexText.body
                              .copyWith(fontWeight: FontWeight.w600)),
                      Text(count,
                          textAlign: TextAlign.center,
                          style: context.wex.label),
                    ]),
              ),
            ),
          ),
        ),
      );
}

class _RailSkeleton extends StatelessWidget {
  const _RailSkeleton();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          Expanded(child: SkeletonBox(height: 260, radius: Radii.card)),
          SizedBox(width: 12),
          Expanded(child: SkeletonBox(height: 260, radius: Radii.card)),
        ]),
      );
}
