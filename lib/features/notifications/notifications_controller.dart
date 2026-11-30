import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/failure.dart';
import '../../core/network/api_exception.dart';
import '../../data/models/app_notification.dart';
import '../../data/repositories/notification_repository.dart';

class NotifState {
  final List<AppNotification> items;
  final int? nextCursor;
  final String? filter; // null | 'orders' | 'promos'
  final bool loading;
  final bool loadingMore;
  final bool error;
  final Failure? failure;
  const NotifState({
    this.items = const [],
    this.nextCursor,
    this.filter,
    this.loading = true,
    this.loadingMore = false,
    this.error = false,
    this.failure,
  });

  NotifState copyWith({
    List<AppNotification>? items,
    Object? nextCursor = _keep,
    Object? filter = _keep,
    bool? loading,
    bool? loadingMore,
    bool? error,
    Object? failure = _keep,
  }) =>
      NotifState(
        items: items ?? this.items,
        nextCursor:
            identical(nextCursor, _keep) ? this.nextCursor : nextCursor as int?,
        filter: identical(filter, _keep) ? this.filter : filter as String?,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        error: error ?? this.error,
        failure: identical(failure, _keep) ? this.failure : failure as Failure?,
      );
  static const _keep = Object();
  bool get hasMore => nextCursor != null;
}

/// Notification center list: filter chips, cursor pagination, optimistic read/delete.
class NotificationsController extends StateNotifier<NotifState> {
  final NotificationRepository repo;
  final void Function() onUnreadChanged;
  NotificationsController(this.repo, this.onUnreadChanged)
      : super(const NotifState()) {
    refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(
        loading: state.items.isEmpty, error: false, failure: null);
    try {
      final p = await repo.page(type: state.filter);
      state = state.copyWith(
          items: p.items, nextCursor: p.nextCursor, loading: false);
    } on ApiException catch (e) {
      state = state.copyWith(
          loading: false, error: state.items.isEmpty, failure: e.failure);
    }
  }

  Future<void> setFilter(String? f) async {
    if (f == state.filter) return;
    state = NotifState(filter: f);
    await refresh();
  }

  Future<void> loadMore() async {
    final c = state.nextCursor;
    if (c == null || state.loadingMore) return;
    state = state.copyWith(loadingMore: true);
    try {
      final p = await repo.page(cursor: c, type: state.filter);
      state = state.copyWith(
          items: [...state.items, ...p.items],
          nextCursor: p.nextCursor,
          loadingMore: false);
    } catch (_) {
      state = state.copyWith(loadingMore: false);
    }
  }

  Future<void> markRead(AppNotification n) async {
    if (n.isRead) return;
    _replace(n.id, (x) => x.copyWith(isRead: true));
    try {
      await repo.markRead(n.id);
    } catch (_) {
      _replace(n.id, (x) => x.copyWith(isRead: false));
    }
    onUnreadChanged();
  }

  Future<void> markAll() async {
    final before = state.items;
    state = state
        .copyWith(items: [for (final n in before) n.copyWith(isRead: true)]);
    try {
      await repo.markAllRead();
    } catch (_) {
      state = state.copyWith(items: before);
    }
    onUnreadChanged();
  }

  /// Removes locally right away; the server delete runs only if [commit] is called (no undo).
  int? removeLocal(AppNotification n) {
    final i = state.items.indexWhere((x) => x.id == n.id);
    if (i < 0) return null;
    state = state.copyWith(items: [...state.items]..removeAt(i));
    return i;
  }

  void restore(AppNotification n, int index) {
    final list = [...state.items];
    list.insert(index.clamp(0, list.length), n);
    state = state.copyWith(items: list);
  }

  Future<void> commitDelete(AppNotification n) async {
    try {
      await repo.delete(n.id);
    } catch (_) {
      if (mounted) restore(n, 0);
    }
    if (mounted) onUnreadChanged();
  }

  void _replace(int id, AppNotification Function(AppNotification) f) {
    state = state
        .copyWith(items: [for (final n in state.items) n.id == id ? f(n) : n]);
  }
}
