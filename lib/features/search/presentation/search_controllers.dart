import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../wishlist/presentation/wishlist_controller.dart'
    show keyValueStoreProvider;
import '../data/search_data.dart';
import '../domain/search_models.dart';

class SuggestionsState {
  final String query;
  final bool loading;
  final Suggestions suggestions;
  const SuggestionsState(
      {this.query = '',
      this.loading = false,
      this.suggestions = Suggestions.empty});
}

/// Suggestions while typing: one request per pause (300 ms), at least 2 characters, answers that
/// arrive after a newer keystroke are dropped, failures just show no suggestions.
class SuggestionsController extends StateNotifier<SuggestionsState> {
  final SearchRepository _repo;
  final Duration debounce;
  final int minChars;
  Timer? _timer;
  int _seq = 0;

  SuggestionsController(this._repo,
      {this.debounce = const Duration(milliseconds: 300), this.minChars = 2})
      : super(const SuggestionsState());

  void onChanged(String raw) {
    final q = raw.trim();
    _timer?.cancel();
    final seq = ++_seq;
    if (q.length < minChars) {
      state = const SuggestionsState();
      return;
    }
    state = SuggestionsState(
        query: q, loading: true, suggestions: state.suggestions);
    _timer = Timer(debounce, () async {
      try {
        final s = await _repo.suggestions(q);
        if (seq == _seq && mounted) {
          state = SuggestionsState(query: q, suggestions: s);
        }
      } catch (_) {
        if (seq == _seq && mounted) state = SuggestionsState(query: q);
      }
    });
  }

  void reset() {
    _timer?.cancel();
    _seq++;
    state = const SuggestionsState();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final searchRepositoryProvider = Provider<SearchRepository>(
    (ref) => ApiSearchRepository(ref.read(serverTimeApiProvider)));

final suggestionsControllerProvider =
    StateNotifierProvider.autoDispose<SuggestionsController, SuggestionsState>(
        (ref) => SuggestionsController(ref.read(searchRepositoryProvider)));

final recentSearchesStoreProvider = Provider<RecentSearchesStore>(
    (ref) => RecentSearchesStore(ref.read(keyValueStoreProvider)));

class RecentSearchesController extends StateNotifier<List<String>> {
  final RecentSearchesStore _store;
  RecentSearchesController(this._store) : super(const []) {
    _store.read().then((l) {
      if (mounted) state = l;
    });
  }

  Future<void> add(String term) async {
    final l = await _store.add(term);
    if (mounted) state = l;
  }

  Future<void> remove(String term) async {
    final l = await _store.remove(term);
    if (mounted) state = l;
  }

  Future<void> clear() async {
    await _store.clear();
    if (mounted) state = const [];
  }
}

final recentSearchesProvider =
    StateNotifierProvider<RecentSearchesController, List<String>>((ref) =>
        RecentSearchesController(ref.read(recentSearchesStoreProvider)));
