import '../../../data/models/product.dart';

const recentlyViewedMax = 12;

/// Most recent first; viewing a product again moves it to the front; capped at [max].
List<ProductListItem> addRecentlyViewed(
        List<ProductListItem> current, ProductListItem p,
        {int max = recentlyViewedMax}) =>
    [
      p,
      for (final e in current)
        if (e.id != p.id) e
    ].take(max).toList();
