import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/data/models/app_notification.dart';

AppNotification _n(Map<String, Object?> j) => AppNotification.fromJson({
      'id': 1,
      'title': 't',
      'body': 'b',
      ...j,
    });

void main() {
  test('order notification opens the order from type + order_number', () {
    expect(
        _n({
          'type': 'payment_approved',
          'data': {'order_number': 'WEX-251201-AB12C'}
        }).route,
        '/orders/WEX-251201-AB12C');
  });

  test('a url / deep_link / route in the data is never followed', () {
    for (final k in ['url', 'route', 'path', 'link']) {
      expect(
          _n({
            'type': 'announcement',
            'data': {k: '/admin/orders/X'}
          }).route,
          isNull,
          reason: k);
    }
    expect(_n({'type': 'announcement', 'deep_link': '/admin/orders/X'}).route,
        isNull);
    expect(
        _n({
          'type': 'order_created',
          'order_number': 'WEX-251201-AB12C',
          'deep_link': '/admin/orders/X',
          'data': {'url': '/admin/orders/X'}
        }).route,
        '/orders/WEX-251201-AB12C');
  });

  test('admin-only types have no route', () {
    expect(
        _n({
          'type': 'admin_new_order',
          'order_number': 'WEX-251201-AB12C',
        }).route,
        isNull);
  });

  test('account notices still open the account screen', () {
    expect(_n({'type': 'account_deletion_requested'}).route, '/account');
  });
}
