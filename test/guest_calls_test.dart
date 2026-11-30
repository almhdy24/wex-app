import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/data/models/order.dart';
import 'package:wex_app/data/repositories/notification_repository.dart';
import 'package:wex_app/data/repositories/order_repository.dart';
import 'package:wex_app/features/product/presentation/product_providers.dart';

import 'support/harness.dart';

/// Any call on these repositories fails the test: guests must never reach them.
class _NoOrders implements OrderRepository {
  @override
  Future<List<OrderListItem>> list() async =>
      throw StateError('guest called /orders');
  @override
  Object? noSuchMethod(Invocation i) =>
      throw StateError('guest called ${i.memberName}');
}

class _NoNotifications implements NotificationRepository {
  @override
  Object? noSuchMethod(Invocation i) =>
      throw StateError('guest called ${i.memberName}');
}

void main() {
  test('guests never call authenticated endpoints', () async {
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuth()),
      orderRepositoryProvider.overrideWithValue(_NoOrders()),
      notificationRepositoryProvider.overrideWithValue(_NoNotifications()),
    ]);
    addTearDown(c.dispose);
    expect(await c.read(ordersListProvider.future), isEmpty);
    expect(await c.read(unreadCountProvider.future), 0);
    expect(await c.read(alertsProvider.future), isEmpty);
  });
}
