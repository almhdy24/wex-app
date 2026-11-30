import '../../../core/network/api_client.dart';
import '../../../data/models/product.dart';
import '../domain/wishlist_repository.dart';

class ApiWishlistRepository implements WishlistRepository {
  final ApiClient api;
  ApiWishlistRepository(this.api);

  @override
  Future<List<ProductListItem>> fetch() async {
    final env = await api.get('/wishlist');
    final data = env.data;
    // {ids:[...], items:[...]}; ids give the order, items the content.
    final raw = data is Map ? data['items'] : data;
    return [
      for (final e in (raw is List ? raw : const <Object?>[]))
        if (e is Map) ProductListItem.fromJson(Map<String, dynamic>.from(e))
    ];
  }

  @override
  Future<void> add(int productId) async {
    await api.post('/wishlist', body: {'product_id': productId});
  }

  @override
  Future<void> remove(int productId) async {
    await api.delete('/wishlist/$productId');
  }
}
