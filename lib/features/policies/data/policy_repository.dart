import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/storage/storage_providers.dart';
import '../domain/policy_document.dart';

/// Downloads the raw text at [url]; throws on any failure. Overridden by a fake in tests.
typedef PolicyFetcher = Future<String> Function(String url);

final policyFetcherProvider = Provider<PolicyFetcher>((ref) {
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 10),
    responseType: ResponseType.plain,
  ));
  return (url) async {
    final r = await dio.get<String>(url);
    final body = r.data;
    if (r.statusCode != 200 || body == null) {
      throw DioException(requestOptions: r.requestOptions, response: r);
    }
    return body;
  };
});

final policyRepositoryProvider = Provider((ref) => PolicyRepository(
    ref.read(policyFetcherProvider), ref.read(keyValueStoreProvider)));

/// Policy pages: the last good copy is kept on the device, so a page opened before opens again
/// offline. A cached copy is shown at once and refreshed in the background for next time.
class PolicyRepository {
  final PolicyFetcher _fetch;
  final KeyValueStore _store;
  final String origin;
  PolicyRepository(this._fetch, this._store, {this.origin = Env.origin});

  static String cacheKey(String slug) => 'wex_policy_v1_$slug';

  Future<PolicyDocument> load(String slug) async {
    final cachedRaw = await _store.read(cacheKey(slug));
    if (cachedRaw != null) {
      try {
        final doc = PolicyDocument.parse(cachedRaw);
        refresh(slug).ignore();
        return doc;
      } on FormatException {
        await _store.remove(cacheKey(slug));
      }
    }
    return refresh(slug);
  }

  /// Fetches, validates and caches the page. Throws when offline or the export is broken.
  Future<PolicyDocument> refresh(String slug) async {
    final raw = await _fetch('$origin/policies/$slug.json');
    final doc = PolicyDocument.parse(raw);
    await _store.write(cacheKey(slug), raw);
    return doc;
  }
}
