import '../../../data/models/product.dart';
import 'catalog_query.dart';
import 'facets.dart';

class CursorPage {
  final List<ProductListItem> items;
  final String? nextCursor;
  final bool hasMore;

  /// Only sent with the first page.
  final int? total;
  const CursorPage(this.items, this.nextCursor, this.hasMore, this.total);
}

abstract interface class ProductListingRepository {
  Future<CursorPage> list(CatalogQuery query, {String? cursor, int limit});
  Future<Facets> facets(CatalogQuery query);
}
