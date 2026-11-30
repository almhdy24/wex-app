import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/design/colors.g.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/design/typography.dart';
import '../../core/format/plural.dart';
import '../../core/format/store_status.dart';
import '../../core/network/app_config.dart';
import '../../core/utils/arabic_duration.dart';
import '../../core/utils/launchers.dart';
import '../../data/models/product.dart';
import '../../data/models/shop.dart';
import '../../data/repositories/product_repository.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/brand_logo.dart';
import '../../ui/buttons.dart';
import '../../ui/cart_action.dart';
import '../../ui/icons.dart';
import '../../ui/notif_action.dart';
import '../../ui/product_card.dart';
import '../../ui/section_header.dart';
import '../../ui/skeleton.dart';
import '../../ui/states.dart';
import '../../ui/tag.dart';
import '../product/presentation/product_widgets.dart';
import '../promotions/promo_actions.dart';
import '../promotions/promo_carousel.dart';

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
                          const Expanded(
                              child: Text('ابحث عن لابتوب أو ماركة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: WexText.body)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              const _Strip(),
              const PromoCarousel(),
              // Categories
              const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('تسوّق حسب الفئة', style: WexText.titleM)),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  _CategoryCell(
                      LucideIcons.laptop,
                      'حواسيب',
                      counts['laptop'] == null
                          ? null
                          : devicesLabel(counts['laptop']!),
                      () => context.go('/catalog?type=laptop')),
                  const SizedBox(width: 12),
                  _CategoryCell(
                      LucideIcons.smartphone,
                      'هواتف',
                      counts['phone'] == null
                          ? null
                          : devicesLabel(counts['phone']!),
                      () => context.go('/catalog?type=phone')),
                  const SizedBox(width: 12),
                  _CategoryCell(
                      LucideIcons.headphones,
                      'ملحقات',
                      counts['accessory'] == null
                          ? null
                          : piecesLabel(counts['accessory']!),
                      () => context.go('/catalog?type=accessory')),
                ]),
              ),
              const SizedBox(height: 24),
              _TrustRow(
                  lockHours:
                      shop?.lockHours ?? AppConfig.defaults.priceLockHours),
              const SizedBox(height: 24),
              // Latest
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SectionHeader('أحدث الأجهزة',
                    onSeeAll: () => context.go('/catalog')),
              ),
              const SizedBox(height: 4),
              featured.when(
                loading: () => const SkeletonScope(child: _RailSkeleton()),
                error: (e, _) => ErrorState(
                    error: e,
                    message: 'تعذّر تحميل الأجهزة. حاول مرة أخرى.',
                    onRetry: () => ref.invalidate(featuredProvider)),
                data: (page) => page.items.isEmpty
                    ? const EmptyState(
                        icon: LucideIcons.packageOpen,
                        title: 'لا توجد أجهزة معروضة الآن',
                        body: 'لا توجد أجهزة معروضة الآن. عد لاحقًا.')
                    : _Rail(items: page.items),
              ),
              if (deals.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SectionHeader('عروض مميزة')),
                const SizedBox(height: 4),
                _Rail(items: deals),
              ],
              const Padding(
                  padding: EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: RecentlyViewedRail()),
              const SizedBox(height: 24),
              if (shop != null && shop.whatsapp.isNotEmpty)
                _HelpRow(whatsapp: shop.whatsapp),
              if (shop != null) ...[
                const SizedBox(height: 24),
                _StoreCard(shop: shop)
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

class _CategoryCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? count;
  final VoidCallback onTap;
  const _CategoryCell(this.icon, this.label, this.count, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: label,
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
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 28, color: context.wex.text),
                      const SizedBox(height: 8),
                      Text(label,
                          style: WexText.body
                              .copyWith(fontWeight: FontWeight.w600)),
                      if (count != null) Text(count!, style: context.wex.label),
                    ]),
              ),
            ),
          ),
        ),
      );
}

class _TrustRow extends StatelessWidget {
  final int lockHours;
  const _TrustRow({required this.lockHours});
  @override
  Widget build(BuildContext context) {
    final cells = [
      (LucideIcons.badgeCheck, 'أجهزة مستوردة'),
      (LucideIcons.lock, 'تثبيت السعر ${formatHoursAr(lockHours)}'),
      (LucideIcons.truck, 'استلام أو توصيل'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0) const VerticalDivider(width: 1),
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(cells[i].$1, size: 22, color: context.wex.primary),
                        const SizedBox(height: 8),
                        Text(cells[i].$2,
                            textAlign: TextAlign.center,
                            style: context.wex.label
                                .copyWith(color: context.wex.text)),
                      ]),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Horizontal rail: card width from layout math ((screen - 32 - 12) / 2.15), heights follow the content
/// (equal within the rail), never a fixed pixel height.
class _Rail extends StatelessWidget {
  final List<ProductListItem> items;
  const _Rail({required this.items});
  @override
  Widget build(BuildContext context) {
    final cardW = (MediaQuery.of(context).size.width - 32 - 12) / 2.15;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            SizedBox(
                width: cardW,
                child: ProductCard(
                    product: items[i],
                    onTap: () => context.push('/products/${items[i].slug}'))),
          ],
        ]),
      ),
    );
  }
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

class _HelpRow extends StatelessWidget {
  final String whatsapp;
  const _HelpRow({required this.whatsapp});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: context.wex.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.card),
              side: BorderSide(color: context.wex.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.card),
            onTap: () => openWhatsApp(whatsapp, text: 'مرحبًا، أبحث عن جهاز.'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const Icon(LucideIcons.messageCircle,
                    size: 28, color: WexColors.whatsapp),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('لم تجد ما تبحث عنه؟',
                            style: WexText.body
                                .copyWith(fontWeight: FontWeight.w600)),
                        Text(
                            'راسلنا على واتساب ونساعدك في إيجاد الجهاز المناسب.',
                            style: context.wex.bodyS),
                      ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _StoreCard extends StatelessWidget {
  final Shop shop;
  const _StoreCard({required this.shop});
  @override
  Widget build(BuildContext context) {
    final hours = shop.storeHours;
    final status =
        hours == null ? null : storeStatus(DateTime.now().toUtc(), hours);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('المتجر', style: WexText.titleM),
          if (shop.address.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.mapPin, size: 20, color: context.wex.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(shop.address, style: WexText.body)),
            ]),
          ],
          if (shop.workingHours.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.clock, size: 20, color: context.wex.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(shop.workingHours, style: WexText.body)),
            ]),
          ],
          if (status != null) ...[
            const SizedBox(height: 12),
            AppTag(status.text,
                kind: status.isOpen ? TagKind.success : TagKind.neutral),
          ],
          const SizedBox(height: 16),
          Row(children: [
            if (shop.phone.isNotEmpty)
              Expanded(
                  child: SecondaryButton('اتصل بالمحل',
                      icon: LucideIcons.phone,
                      compact: true,
                      onPressed: () => openDialer(shop.phone))),
            if (shop.phone.isNotEmpty && shop.whatsapp.isNotEmpty)
              const SizedBox(width: 8),
            if (shop.whatsapp.isNotEmpty)
              Expanded(
                  child: SecondaryButton('واتساب',
                      icon: LucideIcons.messageCircle,
                      compact: true,
                      onPressed: () => openWhatsApp(shop.whatsapp))),
            if (shop.address.isNotEmpty || shop.shopMapLink.isNotEmpty)
              const SizedBox(width: 8),
            if (shop.address.isNotEmpty || shop.shopMapLink.isNotEmpty)
              Expanded(
                child: SecondaryButton('الخريطة',
                    icon: LucideIcons.map,
                    compact: true,
                    onPressed: () => shop.shopMapLink.isNotEmpty
                        ? openUrl(shop.shopMapLink)
                        : openMaps(shop.address)),
              ),
          ]),
        ]),
      ),
    );
  }
}
