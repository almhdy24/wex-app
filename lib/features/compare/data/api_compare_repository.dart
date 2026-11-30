import '../../../core/network/api_client.dart';
import '../domain/compare_repository.dart';
import '../domain/compare_table.dart';

class ApiCompareRepository implements CompareRepository {
  final ApiClient api;
  ApiCompareRepository(this.api);

  @override
  Future<CompareTable> fetch(List<int> ids) async {
    final env =
        await api.get('/products/compare', query: {'ids': ids.join(',')});
    return parseCompareTable(env.data);
  }
}
