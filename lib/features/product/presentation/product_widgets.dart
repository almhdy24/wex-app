import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/plural.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../../data/models/product.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/buttons.dart';
import '../../../ui/chip_button.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';
import '../../../ui/product_image.dart';
import '../../../ui/tag.dart';
import '../domain/product_alert.dart';
import '../domain/product_meta.dart';
import '../domain/product_share.dart';
import 'product_providers.dart';

/// Condition grade chip; tapping opens the explainer built from the API texts only.
class ConditionGradeChip extends StatelessWidget {
  final String? grade;
  final ProductMeta meta;
  const ConditionGradeChip(
      {super.key, required this.grade, required this.meta});

  @override
  Widget build(BuildContext context) {
    final current = meta.grade(grade);
    if (current == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: '${Ar.gradeTitle}: ${current.label}. ${Ar.gradeTapHint}',
      excludeSemantics: true,
      child: ActionChip(
        avatar: const Icon(LucideIcons.info, size: 18),
        label: Text(current.label),
        onPressed: () => showAppSheet<void>(
          context,
          title: Ar.gradeTitle,
          builder: (ctx) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              for (final g in meta.grades)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: g.value == grade
                        ? ctx.wex.primarySoft
                        : ctx.wex.surface,
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(
                        color:
                            g.value == grade ? ctx.wex.primary : ctx.wex.line),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.label,
                            style: WexText.body
                                .copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(g.explain, style: ctx.wex.bodyS),
                      ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "الدعم بعد البيع: 30 يومًا", only when the product has a support period.
class SupportLine extends StatelessWidget {
  final int? days;
  const SupportLine({super.key, required this.days});

  @override
  Widget build(BuildContext context) {
    final d = days;
    if (d == null || d <= 0) return const SizedBox.shrink();
    final text = Ar.supportLine(daysLabel(d));
    return Row(children: [
      Icon(LucideIcons.shieldCheck, size: 20, color: context.wex.muted),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: WexText.body)),
    ]);
  }
}

class IncludedItems extends StatelessWidget {
  final List<String> items;
  const IncludedItems({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(Ar.includedItems, style: WexText.titleM),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final i in items) AppTag(i),
      ]),
    ]);
  }
}

/// Spec rows grouped like the web store. Without schema fields the rows stay in one list.
class SpecGroupsView extends StatelessWidget {
  final List<SpecGroup> groups;
  final bool titled;
  const SpecGroupsView({super.key, required this.groups, required this.titled});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final g in groups)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: context.wex.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: context.wex.line),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (titled)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                      header: true,
                      child: Text(g.title, style: context.wex.label)),
                ),
              for (var i = 0; i < g.rows.length; i++) ...[
                if (i > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: Text(g.rows[i].label,
                                style: context.wex.bodyS)),
                        const SizedBox(width: 12),
                        Flexible(child: _SpecValue(item: g.rows[i])),
                      ]),
                ),
              ],
            ]),
          ),
      ]);
}

class _SpecValue extends StatelessWidget {
  final SpecItem item;
  const _SpecValue({required this.item});

  @override
  Widget build(BuildContext context) {
    final chips = item.chips;
    if (chips != null) {
      return Wrap(
          alignment: WrapAlignment.end,
          spacing: 6,
          runSpacing: 6,
          children: [for (final c in chips) AppTag(c, dense: true)]);
    }
    final latin = RegExp(r'^[\x00-\x7F\s]+$').hasMatch(item.value.trim());
    return Text(item.value,
        textDirection: latin ? TextDirection.ltr : TextDirection.rtl,
        textAlign: TextAlign.end,
        style: WexText.body.copyWith(fontWeight: FontWeight.w600));
  }
}

/// Share button for the top bar (system share sheet, or copy when it is not available).
class ShareProductButton extends ConsumerWidget {
  final ProductDetail product;
  const ShareProductButton({super.key, required this.product});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: Ar.shareProduct(product.title.full),
          icon: const Icon(LucideIcons.share2, size: 22),
          onPressed: () async {
            final text = productShareText(product.title.full, product.slug);
            final shared = await ref
                .read(shareServiceProvider)
                .shareText(text, subject: product.title.full);
            if (!shared && context.mounted) {
              await Clipboard.setData(
                  ClipboardData(text: productShareUrl(product.slug)));
              if (context.mounted) AppToast.success(context, Ar.linkCopied);
            }
          },
        ),
      );
}

/// Share as a compact chip-button (same behaviour as [ShareProductButton]).
class ShareChipButton extends ConsumerWidget {
  final ProductDetail product;
  const ShareChipButton({super.key, required this.product});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChipButton(
        label: Ar.shareChip,
        icon: LucideIcons.share2,
        onPressed: () => unawaited(shareProduct(context, ref, product)),
      );
}

/// System share sheet, or copy the link when it is not available.
Future<void> shareProduct(
    BuildContext context, WidgetRef ref, ProductDetail product) async {
  final text = productShareText(product.title.full, product.slug);
  final shared = await ref
      .read(shareServiceProvider)
      .shareText(text, subject: product.title.full);
  if (!shared && context.mounted) {
    await Clipboard.setData(ClipboardData(text: productShareUrl(product.slug)));
    if (context.mounted) AppToast.success(context, Ar.linkCopied);
  }
}

/// Back-in-stock (when out of stock) or price-drop alert. Guests are asked to sign in first.
class AlertButton extends ConsumerStatefulWidget {
  final ProductDetail product;

  /// Compact chip-button (product action row) instead of the full-width button.
  final bool chip;
  const AlertButton({super.key, required this.product, this.chip = false});
  @override
  ConsumerState<AlertButton> createState() => _AlertButtonState();
}

class _AlertButtonState extends ConsumerState<AlertButton> {
  bool _busy = false;

  AlertType get _type =>
      widget.product.isOutOfStock ? AlertType.backInStock : AlertType.priceDrop;

  Future<bool> _ensureSignedIn() async {
    if (ref.read(authControllerProvider).isAuthenticated) return true;
    final go = await showAppSheet<bool>(
      context,
      title: Ar.alertLoginTitle,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(Ar.alertLoginBody, style: WexText.body),
          const SizedBox(height: 16),
          PrimaryButton(Ar.signIn,
              onPressed: () => Navigator.of(ctx).pop(true)),
        ]),
      ),
    );
    if (go != true || !mounted) return false;
    await context.push<void>('/login');
    return mounted && ref.read(authControllerProvider).isAuthenticated;
  }

  Future<void> _toggle(ProductAlert? existing) async {
    if (!await _ensureSignedIn() || !mounted) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(alertsRepositoryProvider);
      if (existing != null) {
        await repo.delete(existing.id);
      } else {
        await repo.create(widget.product.id, _type);
      }
      ref.invalidate(alertsProvider);
      if (mounted) {
        AppToast.success(
            context, existing != null ? Ar.alertRemoved : Ar.alertCreated);
      }
    } catch (e) {
      if (mounted) AppToast.failure(context, failureOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(appConfigProvider.select((s) => s.config.flag('alerts')))) {
      return const SizedBox.shrink();
    }
    final alerts =
        ref.watch(alertsProvider).valueOrNull ?? const <ProductAlert>[];
    final existing = activeAlert(alerts, widget.product.id, _type);
    if (widget.chip) {
      return ChipButton(
          label: existing != null
              ? Ar.alertCancel
              : (_type == AlertType.backInStock
                  ? Ar.alertBackInStock
                  : Ar.alertChip),
          icon: existing != null ? LucideIcons.bellOff : LucideIcons.bellRing,
          selected: existing != null,
          onPressed: _busy ? null : () => unawaited(_toggle(existing)));
    }
    final label = existing != null
        ? Ar.alertCancel
        : (_type == AlertType.backInStock
            ? Ar.alertBackInStock
            : Ar.alertPriceDrop);
    return SecondaryButton(label,
        icon: existing != null ? LucideIcons.bellOff : LucideIcons.bellRing,
        onPressed: _busy ? null : () => unawaited(_toggle(existing)));
  }
}

/// The recently viewed products that may be shown: [all] (most recent first) without the products
/// in [excludeIds] (already on screen, or the current product). Empty when fewer than [minItems]
/// remain, so a section never shows a lone leftover.
List<ProductListItem> recentlyViewedToShow(List<ProductListItem> all,
    {Set<int> excludeIds = const {}, int minItems = 1}) {
  final list = [
    for (final p in all)
      if (!excludeIds.contains(p.id)) p
  ];
  return list.length < minItems ? const [] : list;
}

/// Horizontal rail of the products viewed lately (device only, 12 at most).
class RecentlyViewedRail extends ConsumerWidget {
  final int? excludeId;

  /// Products already visible elsewhere on the screen (home: the new arrivals).
  final Set<int> excludeIds;

  /// The rail is hidden when fewer products than this remain (home: 2).
  final int minItems;

  /// Space above the title, drawn only when the rail has items.
  final double topGap;
  const RecentlyViewedRail(
      {super.key,
      this.excludeId,
      this.excludeIds = const {},
      this.minItems = 1,
      this.topGap = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ProductRail(
      title: Ar.recentlyViewed,
      topGap: topGap,
      items: recentlyViewedToShow(ref.watch(recentlyViewedProvider),
          excludeIds: {...excludeIds, if (excludeId != null) excludeId!},
          minItems: minItems));
}

/// Titled horizontal rail of small product tiles (renders nothing when empty).
class ProductRail extends StatelessWidget {
  final String title;
  final List<ProductListItem> items;
  final double topGap;
  const ProductRail(
      {super.key, required this.title, required this.items, this.topGap = 0});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (topGap > 0) SizedBox(height: topGap),
      Text(title, style: WexText.titleM),
      const SizedBox(height: 12),
      // Content-sized (no fixed height): large text scales never overflow.
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            _RailItem(product: items[i]),
          ],
        ]),
      ),
    ]);
  }
}

class _RailItem extends StatelessWidget {
  final ProductListItem product;
  const _RailItem({required this.product});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Semantics(
      button: true,
      label: Ar.recentItemLabel(p.title.full),
      excludeSemantics: true,
      child: SizedBox(
        width: 132,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => context.push('/products/${p.slug}'),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ProductPhoto(
                url: p.thumbUrl, // the 480 variant, 4:3 cover
                padding: 0,
                fit: BoxFit.cover,
                memWidth: 480,
                radius: BorderRadius.circular(Radii.control)),
            const SizedBox(height: 6),
            Text(p.title.full,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: WexText.bodyS.copyWith(color: context.wex.text)),
            const SizedBox(height: 2),
            MoneyText(p.priceSdg, style: WexText.priceM),
          ]),
        ),
      ),
    );
  }
}

/// ONE callout for the return rule and the sale note: shield icon, brand-tint card, two short
/// lines in a strong text colour at 14 sp (the owner's texts, unchanged).
class ReturnCallout extends StatelessWidget {
  const ReturnCallout({super.key});

  @override
  Widget build(BuildContext context) {
    final wex = context.wex;
    final style = WexText.body.copyWith(
        fontSize: 14,
        height: 22 / 14,
        color: wex.isDark ? wex.onPrimarySoft : wex.text);
    return Container(
      key: const ValueKey('return-callout'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: wex.primarySoft,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: wex.primaryLine),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.shieldCheck, size: 22, color: wex.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Ar.returnNote, style: style),
            const SizedBox(height: 8),
            Text(Ar.saleNote, style: style),
          ]),
        ),
      ]),
    );
  }
}
