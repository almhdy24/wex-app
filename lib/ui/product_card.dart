import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design/palette.dart';
import '../core/design/spacing.dart';
import '../core/design/typography.dart';
import '../core/format/money.dart';
import '../core/format/plural.dart';
import '../core/format/spec_summary.dart';
import '../core/utils/spec_normalizer.dart';
import '../core/widgets/fly_to_cart.dart';
import '../data/models/product.dart';
import '../features/cart/cart_controller.dart';
import '../features/wishlist/presentation/wishlist_heart.dart';
import 'icons.dart';
import 'money_text.dart';
import 'product_image.dart';
import 'qty_stepper.dart';
import 'tag.dart';

/// Product card. Top: 4:3 cover image (server 640x480 card variant) with the heart at the
/// top-start corner and, when the product can be added, a 40 px round add button at the
/// bottom-end corner of the IMAGE. Below: condition chip (+ stock chip only when 1-2 left),
/// brand, title (2 lines), one-line spec summary and the price on its own full-width row.
class ProductCard extends ConsumerStatefulWidget {
  final ProductListItem product;
  final VoidCallback onTap;
  const ProductCard({super.key, required this.product, required this.onTap});
  @override
  ConsumerState<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends ConsumerState<ProductCard> {
  bool _justAdded = false;
  final _btnKey = GlobalKey();

  void _add() {
    final p = widget.product;
    ref.read(cartControllerProvider.notifier).addListItem(p);
    HapticFeedback.lightImpact();
    flyToCart(_btnKey.currentContext ?? context, imageUrl: p.cardUrl);
    setState(() => _justAdded = true);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _justAdded = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final t = p.title;
    final cond = conditionChipLabel(p.condition, p.conditionGrade);
    final low = p.isOutOfStock ? null : lowStockLabel(p.stockQty);
    final chips = p.specChips.isNotEmpty ? p.specChips : specChips(p.specs);
    final summary = specSummary(chips);
    final inCart = ref
        .watch(cartControllerProvider)
        .where((e) => e.productId == p.id)
        .firstOrNull;
    final cart = ref.read(cartControllerProvider.notifier);

    final addButton = Semantics(
      container: true,
      button: true,
      label: 'أضف ${t.full} إلى السلة',
      excludeSemantics: true,
      child: Material(
        key: _btnKey,
        color: context.wex.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _add,
          child: SizedBox(
            width: 40,
            height: 40,
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: Icon(_justAdded ? LucideIcons.check : LucideIcons.plus,
                  key: ValueKey(_justAdded),
                  size: 20,
                  color: context.wex.onPrimary),
            ),
          ),
        ),
      ),
    );

    final showAdd = !p.isOutOfStock && inCart == null;
    final chipRow = <Widget>[
      if (cond.isNotEmpty) AppTag(cond, dense: true),
      if (p.isOutOfStock)
        const AppTag('نفد من المخزون', kind: TagKind.danger, dense: true)
      else if (low != null)
        AppTag(low, kind: TagKind.sun, dense: true),
    ];

    return Semantics(
      button: true,
      label: '${t.full}، ${formatMoney(p.priceSdg)}',
      child: Material(
        color: context.wex.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: context.wex.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(children: [
                    // 4:3 cover crop of the server card image (640x480), never the tiny thumb.
                    ProductPhoto(
                      url: p.cardUrl,
                      heroTag: 'product-${p.id}',
                      memWidth: 640,
                      fit: BoxFit.cover,
                      padding: 0,
                      radius: BorderRadius.circular(8),
                    ),
                    PositionedDirectional(
                        top: kHeartPositionOffset,
                        start: kHeartPositionOffset,
                        child: WishlistHeart(product: p)),
                    if (showAdd)
                      PositionedDirectional(
                          bottom: 8, end: 8, child: addButton),
                  ]),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (chipRow.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Wrap(
                                  spacing: 4, runSpacing: 4, children: chipRow),
                            ),
                          if (t.brand.isNotEmpty)
                            Text(t.brand,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textDirection: TextDirection.ltr,
                                style: context.wex.label),
                          Text(t.model,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: _isLatin(t.model)
                                  ? TextDirection.ltr
                                  : TextDirection.rtl,
                              textAlign: TextAlign.start,
                              style: WexText.body
                                  .copyWith(fontWeight: FontWeight.w600)),
                          if (summary.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(summary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.start,
                                style: context.wex.label.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ])),
                          ],
                          const SizedBox(height: 8),
                          // Price: its own full-width row, nothing beside it.
                          SizedBox(
                            width: double.infinity,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (p.isDeal)
                                    MoneyText(p.compareAtSdg!,
                                        style: context.wex.label, strike: true),
                                  MoneyText(p.priceSdg),
                                ]),
                          ),
                          if (inCart != null && !p.isOutOfStock) ...[
                            const SizedBox(height: 8),
                            QtyStepper(
                              quantity: inCart.quantity,
                              max: inCart.maxQty,
                              onInc: () =>
                                  cart.setQuantity(p.id, inCart.quantity + 1),
                              onDec: () =>
                                  cart.setQuantity(p.id, inCart.quantity - 1),
                            ),
                          ],
                        ]),
                  ),
                ]),
          ),
        ),
      ),
    );
  }

  static bool _isLatin(String s) =>
      RegExp(r'^[\x00-\x7F\s]+$').hasMatch(s.trim());
}

/// Two-column rows with equal card heights (content-driven; no fixed child aspect ratio).
List<Widget> productRows(
    List<ProductListItem> items, Widget Function(ProductListItem) card,
    {double gap = 12}) {
  final rows = <Widget>[];
  for (var i = 0; i < items.length; i += 2) {
    final a = items[i];
    final b = i + 1 < items.length ? items[i + 1] : null;
    rows.add(Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: card(a)),
          SizedBox(width: gap),
          Expanded(child: b == null ? const SizedBox.shrink() : card(b)),
        ]),
      ),
    ));
  }
  return rows;
}
