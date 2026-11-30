import 'compare_table.dart';

abstract interface class CompareRepository {
  /// 2 to 3 product ids; the order is kept in the result.
  Future<CompareTable> fetch(List<int> ids);
}
