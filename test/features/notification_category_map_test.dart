import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/features/notifications/notification_router.dart';

/// The API owns the type list (`PushTemplates::CATEGORY_MAP`). Read from the sibling wex-api
/// checkout; skipped when it is not there.
final _php = File('../wex-api/app/Config/PushTemplates.php');

Map<String, String> _categoryMap() {
  final src = _php.readAsStringSync();
  final body =
      RegExp(r'CATEGORY_MAP\s*=\s*\[(.*?)\];', dotAll: true).firstMatch(src)!;
  return {
    for (final m
        in RegExp(r"'([a-z_]+)'\s*=>\s*'([a-z_]+)'").allMatches(body.group(1)!))
      m.group(1)!: m.group(2)!
  };
}

/// Customer types that open the notification list instead of an order, with the reason.
const _listOnly = {
  'announcement': 'broadcast, not about one order',
  'price_alert': 'about a product, opens the list',
  'back_in_stock': 'about a product, opens the list',
  'test': 'diagnostic push, opens the list',
};

const _orderCategories = {'order_updates', 'price_lock', 'payment_updates'};

void main() {
  final skip = _php.existsSync()
      ? null
      : 'wex-api sibling not found (${_php.path}): CATEGORY_MAP test skipped';

  test('every customer type of CATEGORY_MAP is routed or allowlisted', () {
    final map = _categoryMap();
    expect(map.length, greaterThan(10), reason: 'parsed the map');
    for (final e in map.entries) {
      if (e.key.startsWith('admin_')) continue;
      if (_listOnly.containsKey(e.key)) {
        expect(NotificationRouter.orderTypes.contains(e.key), isFalse,
            reason: '${e.key} is allowlisted as list-only');
        expect(
            NotificationRouter.locationFor(
                {'type': e.key, 'order_number': 'WEX-251201-AB12C'}),
            '/notifications');
      } else {
        expect(_orderCategories.contains(e.value), isTrue,
            reason: '${e.key}: new category ${e.value}, route or allowlist it');
        expect(NotificationRouter.orderTypes.contains(e.key), isTrue,
            reason: '${e.key} (${e.value}) is not routed to its order');
        expect(
            NotificationRouter.locationFor(
                {'type': e.key, 'order_number': 'WEX-251201-AB12C'}),
            '/orders/WEX-251201-AB12C');
      }
    }
  }, skip: skip);

  test('no admin type is routed, and the router lists no unknown type', () {
    final map = _categoryMap();
    for (final t in map.keys.where((k) => k.startsWith('admin_'))) {
      expect(NotificationRouter.orderTypes.contains(t), isFalse);
      expect(
          NotificationRouter.locationFor(
              {'type': t, 'order_number': 'WEX-1-A'}),
          isNull);
    }
    for (final t in NotificationRouter.orderTypes) {
      expect(map.containsKey(t), isTrue,
          reason: 'router type $t not in the API');
    }
    expect(_listOnly.keys.every((k) => map.containsKey(k)), isTrue,
        reason: 'stale allowlist entry');
  }, skip: skip);
}
