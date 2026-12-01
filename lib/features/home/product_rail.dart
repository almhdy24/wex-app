import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/product.dart';
import '../../ui/product_card.dart';

/// Product cards on the home screen. With [gridWhenFew] and two products or fewer the cards sit in
/// a 2-column grid (equal halves) instead of a rail, so half the row is not an empty gap. Otherwise a
/// horizontal rail: card width from layout math ((screen - 32 - 12) / 2.15), heights follow the
/// content (equal within the rail), never a fixed pixel height.
class HomeProductRail extends StatelessWidget {
  final List<ProductListItem> items;
  final bool gridWhenFew;
  const HomeProductRail(
      {super.key, required this.items, this.gridWhenFew = false});

  @override
  Widget build(BuildContext context) {
    void open(ProductListItem p) => context.push('/products/${p.slug}');
    if (gridWhenFew && items.length <= 2) {
      return Padding(
        key: const ValueKey('product-grid'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child: i < items.length
                    ? ProductCard(
                        product: items[i], onTap: () => open(items[i]))
                    : const SizedBox.shrink(),
              ),
            ],
          ]),
        ),
      );
    }
    final cardW = (MediaQuery.of(context).size.width - 32 - 12) / 2.15;
    return SingleChildScrollView(
      key: const ValueKey('product-rail'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            SizedBox(
                width: cardW,
                child: ProductCard(
                    product: items[i], onTap: () => open(items[i]))),
          ],
        ]),
      ),
    );
  }
}
