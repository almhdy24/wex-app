import 'compare_table.dart';

abstract interface class CompareRepository {
  /// 2 to 3 product ids; the order is kept in the result. Deleted or unavailable ids are left out
  /// by the API (200 with fewer products, possibly none), so the table can hold fewer products
  /// than ids.
  Future<CompareTable> fetch(List<int> ids);
}
