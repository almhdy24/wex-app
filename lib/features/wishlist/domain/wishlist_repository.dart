import '../../../data/models/product.dart';

/// Server side of the wishlist (GET/POST/DELETE /wishlist).
abstract interface class WishlistRepository {
  /// Newest first, only products that are still on sale.
  Future<List<ProductListItem>> fetch();
  Future<void> add(int productId);
  Future<void> remove(int productId);
}

/// The guest's list, kept on the device until sign-in.
abstract interface class LocalWishlistStore {
  Future<List<ProductListItem>> read();
  Future<void> write(List<ProductListItem> items);
  Future<void> clear();
}
