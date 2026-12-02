import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart' show serverTimeApiProvider;
import '../../../core/errors/failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/storage/storage_providers.dart';
import '../domain/policy_document.dart';

final policyRepositoryProvider = Provider((ref) => PolicyRepository(
    ref.read(serverTimeApiProvider), ref.read(keyValueStoreProvider)));

/// Published page slugs, or null while unknown / offline (links then stay visible).
final activePagesProvider = FutureProvider.autoDispose<Set<String>?>(
    (ref) => ref.read(policyRepositoryProvider).activeSlugs());

sealed class PolicyFetch {
  const PolicyFetch();
}

/// 200: a new copy (already cached).
final class PolicyFresh extends PolicyFetch {
  final PolicyDocument page;
  const PolicyFresh(this.page);
}

/// 304: the cached copy is still current.
final class PolicyUnchanged extends PolicyFetch {
  const PolicyUnchanged();
}

/// 404: the page is not published (the cached copy is forgotten).
final class PolicyGone extends PolicyFetch {
  const PolicyGone();
}

/// Stored pages from `GET /pages/{slug}`. The last good copy per slug and language is kept on the
/// device with its etag; the next request sends `If-None-Match`.
class PolicyRepository {
  final ApiClient _api;
  final KeyValueStore _store;
  PolicyRepository(this._api, this._store);

  static String cacheKey(String slug, String lang) =>
      'wex_page_v2_${slug}_$lang';

  Future<PolicyDocument?> cached(String slug, String lang) async {
    final raw = await _store.read(cacheKey(slug, lang));
    if (raw == null) return null;
    try {
      return PolicyDocument.decode(raw);
    } on FormatException {
      await _store.remove(cacheKey(slug, lang));
      return null;
    }
  }

  Future<void> forget(String slug) async {
    for (final l in const ['ar', 'en']) {
      await _store.remove(cacheKey(slug, l));
    }
  }

  /// Asks the server, sending the saved etag. Throws [ApiException] on a network or server
  /// failure (the caller keeps showing the cached copy).
  Future<PolicyFetch> fetch(String slug, String lang,
      {PolicyDocument? have}) async {
    final etag = have?.etag ?? '';
    try {
      final env = await _api.get('/pages/$slug',
          query: {'lang': lang},
          options:
              etag.isEmpty ? null : Options(headers: {'If-None-Match': etag}));
      if (env.isNotModified && have != null) return const PolicyUnchanged();
      final page = PolicyDocument.fromJson(env.data);
      await _store.write(cacheKey(slug, lang), page.encode());
      return PolicyFresh(page);
    } on FormatException {
      throw ApiException(UnknownFailure(newReference()));
    } on ApiException catch (e) {
      if (e.failure is NotFoundFailure) {
        await forget(slug);
        return const PolicyGone();
      }
      rethrow;
    }
  }

  /// Slugs of the pages that are published, or null when the list cannot be read.
  Future<Set<String>?> activeSlugs() async {
    try {
      final env = await _api.get('/pages/overrides');
      final d = env.data;
      if (d is! List) return null;
      return {
        for (final e in d)
          if (e is Map && e['slug'] is String) e['slug'] as String
      };
    } catch (_) {
      return null;
    }
  }
}
