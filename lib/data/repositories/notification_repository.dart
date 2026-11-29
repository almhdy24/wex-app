import '../../core/network/api_client.dart';
import '../models/app_notification.dart';

class NotificationRepository {
  final ApiClient api;
  NotificationRepository(this.api);

  Future<List<AppNotification>> list() async {
    final env = await api.get('/notifications');
    return (env.data as List? ?? [])
        .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Cursor page. `type` is 'orders' | 'promos' | null (all).
  Future<NotificationPage> page(
      {int? cursor, String? type, int perPage = 20}) async {
    final env = await api.get('/notifications', query: {
      'per_page': perPage,
      if (cursor != null) 'cursor': cursor,
      if (type != null) 'type': type,
    });
    final items = (env.data as List? ?? [])
        .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final next = env.meta?['next_cursor'];
    return NotificationPage(items, next is int ? next : null);
  }

  Future<void> delete(int id) => api.delete('/notifications/$id');

  Future<CenterPrefs> centerPrefs() async {
    final env = await api.get('/notifications/prefs');
    return CenterPrefs.fromJson(Map<String, dynamic>.from(env.data as Map));
  }

  Future<CenterPrefs> updateCenterPrefs(Map<String, bool> changes) async {
    final env = await api.request('PUT', '/notifications/prefs', body: changes);
    return CenterPrefs.fromJson(Map<String, dynamic>.from(env.data as Map));
  }

  Future<int> unreadCount() async {
    final env = await api.get('/notifications/unread-count');
    final d = env.data;
    return (d is Map ? (d['unread_count'] ?? 0) : 0) as int;
  }

  Future<void> markRead(int id) =>
      api.patch('/notifications/$id/read', body: {'noop': true});
  Future<void> markAllRead() =>
      api.post('/notifications/mark-all-read', body: {'noop': true});
}

class NotificationPage {
  final List<AppNotification> items;
  final int? nextCursor;
  const NotificationPage(this.items, this.nextCursor);
}

class CenterPrefs {
  final bool orderUpdates, priceLock, promos;
  const CenterPrefs(
      {this.orderUpdates = true, this.priceLock = true, this.promos = true});
  factory CenterPrefs.fromJson(Map<String, dynamic> j) => CenterPrefs(
        orderUpdates: j['order_updates'] != false,
        priceLock: j['price_lock'] != false,
        promos: j['promos'] != false,
      );
}
