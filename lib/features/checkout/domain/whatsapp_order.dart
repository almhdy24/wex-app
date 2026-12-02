import '../../../core/errors/failure.dart';
import '../../../core/format/money.dart';
import '../../../data/models/cart_item.dart';
import '../../../l10n/tr.dart';

/// The order request could not reach the API at all (no answer, timeout, or 502/503/504 after
/// the retries). A refusal (422, 409, 401...) is NOT this: the server did answer.
bool isUnreachable(Failure f) =>
    f is NetworkFailure ||
    f is TimeoutFailure ||
    (f is ServerFailure && const {502, 503, 504}.contains(f.statusCode));

/// The WhatsApp text for an order that could not be sent: store, one line per item (name,
/// quantity, line price), the total and a request to confirm. [phone] only when the customer
/// already typed it in the checkout form; never an email.
String whatsAppOrderMessage({
  required String storeName,
  required List<CartItem> items,
  required int total,
  String? phone,
}) {
  final p = (phone ?? '').trim();
  return [
    tr('checkout.whatsappMessage', {'store': storeName}),
    for (final i in items)
      tr('checkout.whatsappItem', {
        'name': i.name,
        'qty': i.quantity,
        'price': formatMoney(i.lineTotal),
      }),
    tr('checkout.whatsappTotal', {'total': formatMoney(total)}),
    if (p.isNotEmpty) tr('checkout.whatsappPhone', {'phone': p}),
    tr('checkout.whatsappConfirm'),
  ].join('\n');
}
