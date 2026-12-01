import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/features/notifications/notification_router.dart';

const _orderTypes = [
  'order_created',
  'order_confirmed',
  'order_ready_pickup',
  'order_out_delivery',
  'order_completed',
  'order_cancelled',
  'order_expired',
  'price_lock_expiring',
  'price_lock_extended',
  'payment_proof_uploaded',
  'payment_approved',
  'payment_rejected',
];
const _listTypes = [
  'announcement',
  'price_alert',
  'back_in_stock',
  'account_deletion_requested',
  'account_deletion_cancelled',
  'test',
];
const _adminTypes = [
  'admin_new_order',
  'admin_receipt_uploaded',
  'admin_payment_reminder',
  'admin_low_stock',
  'admin_anything_new',
  'ADMIN_new_order',
];

void main() {
  group('NotificationRouter.locationFor', () {
    for (final t in _orderTypes) {
      test('$t with an order number opens that order', () {
        expect(
            NotificationRouter.locationFor({
              'type': t,
              'order_number': 'WX-2026-0042',
              'notification_id': '9'
            }),
            '/orders/WX-2026-0042');
      });
      test('$t without a usable order number opens the notification list', () {
        expect(NotificationRouter.locationFor({'type': t}), '/notifications');
        expect(NotificationRouter.locationFor({'type': t, 'order_number': ''}),
            '/notifications');
        expect(
            NotificationRouter.locationFor(
                {'type': t, 'order_number': '../admin/orders/1'}),
            '/notifications');
      });
    }

    for (final t in _listTypes) {
      test('$t opens the notification list', () {
        expect(NotificationRouter.locationFor({'type': t}), '/notifications');
        expect(
            NotificationRouter.locationFor({'type': t, 'order_number': 'WX-1'}),
            '/notifications');
      });
    }

    test('an unknown type opens the notification list', () {
      expect(NotificationRouter.locationFor({'type': 'something_new'}),
          '/notifications');
      expect(NotificationRouter.locationFor({'type': ''}), '/notifications');
      expect(NotificationRouter.locationFor({'order_number': 'WX-1'}),
          '/notifications');
    });

    for (final t in _adminTypes) {
      test('admin-only type $t is ignored, even with an order number', () {
        expect(
            NotificationRouter.locationFor(
                {'type': t, 'order_number': 'WX-1', 'notification_id': '3'}),
            isNull);
      });
    }

    test('a null or empty payload goes nowhere', () {
      expect(NotificationRouter.locationFor(null), isNull);
      expect(NotificationRouter.locationFor(const {}), isNull);
    });

    for (final field in ['route', 'path', 'link', 'url', 'deeplink', 'uri']) {
      for (final bad in [
        '/admin/orders/X',
        '/admin',
        'https://evil.example/admin',
        '/anything/else',
      ]) {
        test('$field=$bad in the payload is ignored', () {
          expect(
              NotificationRouter.locationFor({
                'type': 'order_created',
                'order_number': 'WX-1',
                field: bad,
              }),
              '/orders/WX-1');
          expect(
              NotificationRouter.locationFor(
                  {'type': 'announcement', field: bad}),
              '/notifications');
          // With no type at all the injected route still goes nowhere but the list.
          expect(
              NotificationRouter.locationFor({field: bad}), '/notifications');
        });
      }
    }

    test('no input can produce an /admin location', () {
      final inputs = <Map<String, Object?>>[
        for (final t in [..._orderTypes, ..._listTypes, ..._adminTypes, 'x'])
          for (final n in ['WX-1', '/admin/x', '..', 'admin', '%2Fadmin', ''])
            {'type': t, 'order_number': n, 'route': '/admin/orders/X'},
      ];
      for (final d in inputs) {
        final l = NotificationRouter.locationFor(d);
        expect(l == null || !l.startsWith('/admin'), isTrue,
            reason: '$d -> $l');
        expect(l == null || !l.contains('/admin'), isTrue, reason: '$d -> $l');
      }
    });

    test('values that are not strings (numbers, nulls) do not crash', () {
      expect(
          NotificationRouter.locationFor(
              {'type': 'order_created', 'order_number': 42}),
          '/notifications');
      expect(NotificationRouter.locationFor({'type': null}), '/notifications');
    });
  });

  group('payload encoding (foreground local notifications)', () {
    test('round trip keeps every value, including = and separators', () {
      final data = {
        'type': 'order_created',
        'order_number': 'WEX-251201-AB12C',
        'notification_id': '9',
        'body': 'a=b\u0001c',
      };
      expect(
          NotificationRouter.decodePayload(
              NotificationRouter.encodePayload(data)),
          data);
    });
    test('garbage decodes to null, never throws', () {
      for (final s in [null, '', 'not json', '[1,2]', '"x"', '{']) {
        expect(NotificationRouter.decodePayload(s), isNull, reason: '$s');
      }
    });
  });
}
