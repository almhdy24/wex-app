import '../../../data/models/order.dart';
import '../../../l10n/tr.dart';

enum TimelineState { done, current, upcoming, failed }

class TimelineStep {
  final String key;
  final String label;
  final TimelineState state;
  final DateTime? at;
  final String? note;
  const TimelineStep(this.key, this.label, this.state, {this.at, this.note});
}

/// The ONE fallback table for status wording (equal to docs/contracts/order-statuses.json of
/// wex-api; pinned by test). Used only when the API sent no `status_label`.
String orderStatusLabel(OrderStatus s) => switch (s) {
      OrderStatus.pendingPayment => tr('order.status.awaiting_payment'),
      OrderStatus.paymentReview => tr('order.status.receipt_submitted'),
      OrderStatus.confirmed => tr('order.status.paid'),
      OrderStatus.readyForPickup => tr('order.status.ready_pickup'),
      OrderStatus.outForDelivery => tr('order.status.out_for_delivery'),
      OrderStatus.completed => tr('order.status.delivered'),
      OrderStatus.cancelled => tr('order.status.cancelled'),
      OrderStatus.expired => tr('order.status.expired'),
      OrderStatus.unknown => '—',
    };

/// The label to show: the API's `status_label` when present, otherwise the fallback table.
String resolveStatusLabel(String? apiLabel, OrderStatus s) =>
    (apiLabel ?? '').trim().isEmpty ? orderStatusLabel(s) : apiLabel!.trim();

const _created = 'تم استلام الطلب';
const _rejectedNote = 'تم رفض الإشعار. ارفع إشعارًا جديدًا قبل انتهاء المهلة.';

/// The path of an order as the state machine allows it (LOGIC-AUDIT section 1), nothing more:
///
///   created -> payment (waiting / under review / approved) -> ready (pickup) or out for delivery
///   -> completed;  cancelled and expired end the path where it stopped.
///
/// There is no "preparing" state in the API, so none is shown. Dates are only attached where the
/// API gives one (creation = first event, final state = last event). Steps after the current one
/// are "upcoming", never marked as done.
List<TimelineStep> buildOrderTimeline({
  required OrderStatus status,
  required String deliveryType,
  required PaymentState paymentState,
  required List<TimelineEvent> events,
  String? statusLabel,
}) {
  // The API's wording wins for the step that is the order's current status.
  String lab(OrderStatus s) =>
      s == status ? resolveStatusLabel(statusLabel, s) : orderStatusLabel(s);

  final first = events.isEmpty ? null : events.first;
  final last = events.isEmpty ? null : events.last;
  final created = TimelineStep('created', _created, TimelineState.done,
      at: first?.createdAt);

  if (status == OrderStatus.cancelled || status == OrderStatus.expired) {
    return [
      created,
      TimelineStep(status.name, lab(status), TimelineState.failed,
          at: last?.createdAt,
          note: (last?.note ?? '').isEmpty ? null : last!.note),
    ];
  }

  final delivery = deliveryType == 'delivery';
  final paid = status == OrderStatus.confirmed ||
      status == OrderStatus.readyForPickup ||
      status == OrderStatus.outForDelivery ||
      status == OrderStatus.completed;

  final TimelineStep payment;
  if (paid) {
    payment =
        TimelineStep('payment', lab(OrderStatus.confirmed), TimelineState.done);
  } else if (status == OrderStatus.paymentReview) {
    payment = TimelineStep(
        'payment', lab(OrderStatus.paymentReview), TimelineState.current);
  } else {
    payment = TimelineStep(
        'payment', lab(OrderStatus.pendingPayment), TimelineState.current,
        note: paymentState == PaymentState.rejected ? _rejectedNote : null);
  }

  final fulfilStatus =
      delivery ? OrderStatus.outForDelivery : OrderStatus.readyForPickup;
  final fulfilState = switch (status) {
    OrderStatus.completed => TimelineState.done,
    OrderStatus.readyForPickup ||
    OrderStatus.outForDelivery =>
      TimelineState.current,
    _ => TimelineState.upcoming,
  };
  final fulfil = TimelineStep('fulfilment', lab(fulfilStatus), fulfilState);

  final done = TimelineStep(
      'completed',
      lab(OrderStatus.completed),
      status == OrderStatus.completed
          ? TimelineState.done
          : TimelineState.upcoming,
      at: status == OrderStatus.completed ? last?.createdAt : null);

  return [created, payment, fulfil, done];
}
