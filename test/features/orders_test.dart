import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/data/models/order.dart';
import 'package:wex_app/data/repositories/order_repository.dart';
import 'package:wex_app/features/orders/domain/order_summary.dart';
import 'package:wex_app/features/orders/domain/order_timeline.dart';
import 'package:wex_app/features/orders/presentation/order_actions.dart';
import 'package:wex_app/l10n/tr.dart';

import '../support/harness.dart';

List<TimelineEvent> events() => [
      TimelineEvent(
          statusText: 'وصل الطلب', createdAt: DateTime.utc(2026, 11, 1, 10)),
      TimelineEvent(
          statusText: 'x',
          note: 'رُفض الإشعار',
          createdAt: DateTime.utc(2026, 11, 2, 10)),
    ];

List<(String, TimelineState)> view(List<TimelineStep> s) =>
    [for (final e in s) (e.key, e.state)];

void main() {
  test(
      'older orders preserve first-page state and skip page boundary duplicates',
      () {
    OrderListItem order(int id) =>
        OrderListItem.fromJson({'order_number': 'WEX-$id'});
    final first = OrderPage(List.generate(20, order), nextPage: 2);
    final next = first.append(OrderPage([order(19), order(20)]));
    expect(next.items, hasLength(21));
    expect(next.items.last.orderNumber, 'WEX-20');
    expect(next.nextPage, isNull);
    expect(first.items, hasLength(20));
  });

  group('order timeline follows the state machine, nothing invented', () {
    test('waiting for the transfer', () {
      final s = buildOrderTimeline(
          status: OrderStatus.pendingPayment,
          deliveryType: 'pickup',
          paymentState: PaymentState.awaitingProof,
          events: events().take(1).toList());
      expect(view(s), [
        ('created', TimelineState.done),
        ('payment', TimelineState.current),
        ('fulfilment', TimelineState.upcoming),
        ('completed', TimelineState.upcoming),
      ]);
      expect(s[1].label, 'في انتظار التحويل البنكي');
      expect(s[0].at, DateTime.utc(2026, 11, 1, 10));
      expect(s.every((e) => e.label != 'قيد التجهيز'), isTrue);
    });

    test('a rejected receipt says what to do', () {
      final s = buildOrderTimeline(
          status: OrderStatus.pendingPayment,
          deliveryType: 'pickup',
          paymentState: PaymentState.rejected,
          events: events());
      expect(s[1].note, isNotNull);
    });

    test('under review', () {
      final s = buildOrderTimeline(
          status: OrderStatus.paymentReview,
          deliveryType: 'pickup',
          paymentState: PaymentState.underReview,
          events: events());
      expect(s[1].label, 'قيد المراجعة');
      expect(s[1].state, TimelineState.current);
    });

    test('pickup: confirmed then ready for pickup', () {
      final confirmed = buildOrderTimeline(
          status: OrderStatus.confirmed,
          deliveryType: 'pickup',
          paymentState: PaymentState.approved,
          events: events());
      expect(view(confirmed).map((e) => e.$2), [
        TimelineState.done,
        TimelineState.done,
        TimelineState.upcoming,
        TimelineState.upcoming
      ]);
      expect(confirmed[2].label, 'جاهز للاستلام');
      final ready = buildOrderTimeline(
          status: OrderStatus.readyForPickup,
          deliveryType: 'pickup',
          paymentState: PaymentState.approved,
          events: events());
      expect(ready[2].state, TimelineState.current);
    });

    test('delivery uses the delivery step, completed finishes everything', () {
      final out = buildOrderTimeline(
          status: OrderStatus.outForDelivery,
          deliveryType: 'delivery',
          paymentState: PaymentState.approved,
          events: events());
      expect(out[2].label, tr('order.status.out_for_delivery'));
      expect(out[2].state, TimelineState.current);
      final done = buildOrderTimeline(
          status: OrderStatus.completed,
          deliveryType: 'delivery',
          paymentState: PaymentState.approved,
          events: events());
      expect(done.every((e) => e.state == TimelineState.done), isTrue);
      expect(done.last.at, DateTime.utc(2026, 11, 2, 10));
    });

    test('cancelled and expired end the path where it stopped', () {
      for (final st in [OrderStatus.cancelled, OrderStatus.expired]) {
        final s = buildOrderTimeline(
            status: st,
            deliveryType: 'pickup',
            paymentState: PaymentState.expired,
            events: events());
        expect(s.length, 2);
        expect(s.last.state, TimelineState.failed);
        expect(s.last.label, orderStatusLabel(st));
      }
      expect(orderStatusLabel(OrderStatus.expired), 'منتهي الصلاحية');
    });

    test('the API status_label wins for the current status step', () {
      final s = buildOrderTimeline(
          status: OrderStatus.cancelled,
          deliveryType: 'pickup',
          paymentState: PaymentState.expired,
          events: events(),
          statusLabel: 'نص من الخادم');
      expect(s.last.label, 'نص من الخادم');
      final r = buildOrderTimeline(
          status: OrderStatus.readyForPickup,
          deliveryType: 'pickup',
          paymentState: PaymentState.approved,
          events: events(),
          statusLabel: 'نص من الخادم');
      expect(r.map((x) => x.label), contains('نص من الخادم'));
      expect(r.map((x) => x.label),
          contains(orderStatusLabel(OrderStatus.completed)));
    });

    test('no events: still a valid path, no dates', () {
      final s = buildOrderTimeline(
          status: OrderStatus.pendingPayment,
          deliveryType: 'pickup',
          paymentState: PaymentState.awaitingProof,
          events: const []);
      expect(s.first.at, isNull);
    });
  });

  test('order summary text has no payment or contact details', () {
    final o = OrderDetail.fromJson({
      'order_number': 'WEX-20261101-0001',
      'status': 'confirmed',
      'status_label': 'تم تأكيد الدفع',
      'delivery_type': 'pickup',
      'subtotal_sdg': 1000,
      'discount_sdg': 0,
      'coupon_code': 'SAVE10',
      'coupon_discount_sdg': 100,
      'total_sdg': 900,
      'items': [
        {'product_name': 'HP 440', 'quantity': 2, 'line_total_sdg': 1000}
      ],
      'payment_accounts': [
        {'bank_name': 'بنك', 'account_name': 'x', 'account_number': '123456'}
      ],
    });
    final text = orderSummaryText(o, origin: 'https://wex.example');
    expect(text, contains('WEX-20261101-0001'));
    expect(text, contains('HP 440 × 2'));
    expect(text, contains('SAVE10'));
    expect(text, contains('900'));
    expect(text, endsWith('https://wex.example/orders/WEX-20261101-0001'));
    expect(text.contains('123456'), isFalse);
  });

  group('reorder idempotency', () {
    test('a failed reorder retries with the same key, success clears it',
        () async {
      final repo = _Repo()..script.addAll([const NetworkFailure(), null, null]);
      final c = ProviderContainer(overrides: [
        orderRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith((ref) => FakeAuth()),
      ]);
      addTearDown(c.dispose);
      final ctrl = c.read(reorderControllerProvider);
      expect((await ctrl.reorder('WEX-1')).failure, isA<NetworkFailure>());
      expect((await ctrl.reorder('WEX-1')).orderNumber, 'WEX-2');
      expect(repo.keys[0], repo.keys[1]);
      await ctrl
          .reorder('WEX-1'); // a later, deliberate reorder is a new request
      expect(repo.keys[2], isNot(repo.keys[0]));
    });

    test('another source order gets another key', () async {
      final repo = _Repo()..script.addAll([null, null]);
      final c = ProviderContainer(overrides: [
        orderRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith((ref) => FakeAuth()),
      ]);
      addTearDown(c.dispose);
      final ctrl = c.read(reorderControllerProvider);
      await ctrl.reorder('A');
      await ctrl.reorder('B');
      expect(repo.keys[0], isNot(repo.keys[1]));
    });
  });
}

class _Repo extends OrderRepository {
  _Repo() : super(ApiClient());
  final script = <Failure?>[];
  final keys = <String?>[];

  @override
  Future<Map<String, dynamic>> reorder(String number,
      {String? idempotencyKey}) async {
    keys.add(idempotencyKey);
    final f = script.isEmpty ? null : script.removeAt(0);
    if (f != null) throw ApiException(f);
    return {'order_number': 'WEX-2'};
  }
}
