import 'dart:convert';

import '../../../core/storage/key_value_store.dart';
import '../../../data/models/product.dart';
import '../domain/wishlist_repository.dart';

class KeyValueWishlistStore implements LocalWishlistStore {
  final KeyValueStore _kv;
  const KeyValueWishlistStore(this._kv);

  @override
  Future<List<ProductListItem>> read() async {
    final raw = await _kv.read(LocalKeys.wishlistGuest);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (e is Map) ProductListItem.fromJson(Map<String, Object?>.from(e))
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> write(List<ProductListItem> items) => items.isEmpty
      ? _kv.remove(LocalKeys.wishlistGuest)
      : _kv.write(LocalKeys.wishlistGuest,
          jsonEncode([for (final p in items) p.toJson()]));

  @override
  Future<void> clear() => _kv.remove(LocalKeys.wishlistGuest);
}
