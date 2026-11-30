import '../../../core/network/api_client.dart';
import '../domain/account_deletion.dart';

class ApiAccountRepository implements AccountRepository {
  final ApiClient api;
  ApiAccountRepository(this.api);

  @override
  Future<void> sendDeletionCode() async {
    await api.post('/account/deletion-code');
  }

  @override
  Future<DeletionResult> requestDeletion(
      {String? code, String? idToken}) async {
    assert((code == null) != (idToken == null), 'send exactly one proof');
    final env = await api.delete('/account/request-deletion', body: {
      if (code != null) 'code': code,
      if (idToken != null) 'id_token': idToken,
    });
    return DeletionResult.fromJson(env.data);
  }

  @override
  Future<void> cancelDeletion() async {
    await api.post('/account/cancel-deletion');
  }

  @override
  Future<Map<String, Object?>> exportData() async {
    final env = await api.get('/account/export');
    final d = env.data;
    return d is Map ? Map<String, Object?>.from(d) : const {};
  }
}
