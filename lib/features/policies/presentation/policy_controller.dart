import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/policy_repository.dart';
import '../domain/policy_document.dart';

class PolicyViewState {
  final PolicyDocument? page;

  /// Language being shown ('ar' | 'en').
  final String lang;
  final bool loading;
  final Object? error;

  /// 404: the page is not published.
  final bool unavailable;

  /// The network failed and the saved copy is shown ("نسخة محفوظة").
  final bool fromCache;

  /// The English request came back as English: the toggle may show.
  final bool englishAvailable;
  const PolicyViewState({
    this.page,
    this.lang = 'ar',
    this.loading = true,
    this.error,
    this.unavailable = false,
    this.fromCache = false,
    this.englishAvailable = false,
  });

  PolicyViewState copyWith({
    PolicyDocument? page,
    bool clearPage = false,
    String? lang,
    bool? loading,
    Object? error,
    bool clearError = false,
    bool? unavailable,
    bool? fromCache,
    bool? englishAvailable,
  }) =>
      PolicyViewState(
        page: clearPage ? null : (page ?? this.page),
        lang: lang ?? this.lang,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        unavailable: unavailable ?? this.unavailable,
        fromCache: fromCache ?? this.fromCache,
        englishAvailable: englishAvailable ?? this.englishAvailable,
      );
}

final policyControllerProvider = StateNotifierProvider.autoDispose
    .family<PolicyController, PolicyViewState, String>((ref, slug) =>
        PolicyController(ref.read(policyRepositoryProvider), slug));

/// Shows the saved copy at once, revalidates in the background (etag), and keeps the saved copy
/// when the network fails.
class PolicyController extends StateNotifier<PolicyViewState> {
  final PolicyRepository _repo;
  final String slug;
  PolicyController(this._repo, this.slug) : super(const PolicyViewState()) {
    load('ar', probeEnglish: true);
  }

  Future<void> retry() => load(state.lang);

  Future<void> setLang(String lang) {
    if (lang == state.lang) return Future.value();
    return load(lang);
  }

  Future<void> load(String lang, {bool probeEnglish = false}) async {
    final cached = await _repo.cached(slug, lang);
    if (!mounted) return;
    state = PolicyViewState(
      page: cached,
      lang: lang,
      loading: cached == null,
      englishAvailable: state.englishAvailable,
    );
    var ok = false;
    try {
      final r = await _repo.fetch(slug, lang, have: cached);
      if (!mounted) return;
      switch (r) {
        case PolicyFresh():
          state =
              state.copyWith(page: r.page, loading: false, fromCache: false);
          ok = true;
        case PolicyUnchanged():
          state = state.copyWith(loading: false, fromCache: false);
          ok = true;
        case PolicyGone():
          state =
              PolicyViewState(lang: lang, loading: false, unavailable: true);
          return;
      }
    } catch (e) {
      if (!mounted) return;
      state = state.page != null
          ? state.copyWith(loading: false, fromCache: true)
          : state.copyWith(loading: false, error: e);
    }
    if (probeEnglish && (ok || state.page != null)) await _probeEnglish();
  }

  /// The toggle shows only when the English request returns lang 'en'.
  Future<void> _probeEnglish() async {
    final have = await _repo.cached(slug, 'en');
    if (!mounted) return;
    if (have?.lang == 'en') state = state.copyWith(englishAvailable: true);
    try {
      final r = await _repo.fetch(slug, 'en', have: have);
      if (!mounted) return;
      switch (r) {
        case PolicyFresh():
          state = state.copyWith(englishAvailable: r.page.lang == 'en');
        case PolicyUnchanged():
          state = state.copyWith(englishAvailable: have?.lang == 'en');
        case PolicyGone():
          state = state.copyWith(englishAvailable: false);
      }
    } catch (_) {}
  }
}
