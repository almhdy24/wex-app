class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final String? orderNumber;
  final String? url;
  final String? deepLink;
  final bool isRead;
  final DateTime? createdAt;
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.orderNumber,
    this.url,
    this.deepLink,
    this.isRead = false,
    this.createdAt,
  });
  AppNotification copyWith({bool? isRead}) => AppNotification(
      id: id,
      type: type,
      title: title,
      body: body,
      orderNumber: orderNumber,
      url: url,
      deepLink: deepLink,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt);

  /// 'orders' | 'promos' (mirrors NotificationService::GROUPS).
  bool get isPromo =>
      type == 'announcement' ||
      type == 'price_alert' ||
      type == 'back_in_stock';

  /// Where a tap should go: order first, then a server deep link, otherwise nowhere.
  String? get route {
    if (orderNumber != null && orderNumber!.isNotEmpty) {
      return '/orders/$orderNumber';
    }
    final d = deepLink ?? url;
    if (d != null && d.startsWith('/')) return d;
    // Account notices have no link of their own: the account screen shows the state.
    if (type == 'account_deletion_requested' ||
        type == 'account_deletion_cancelled') {
      return '/account';
    }
    return null;
  }

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final data =
        (j['data'] is Map) ? Map<String, dynamic>.from(j['data']) : const {};
    return AppNotification(
      id: (j['id'] ?? 0) as int,
      type: (j['type'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      body: (j['body'] ?? '').toString(),
      orderNumber: (j['order_number'] ?? data['order_number'])?.toString(),
      url: data['url']?.toString(),
      deepLink: j['deep_link']?.toString(),
      isRead: j['is_read'] == true,
      createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()),
    );
  }
}
