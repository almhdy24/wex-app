import 'dart:convert';

import '../../../core/errors/failure.dart';

const orderNotesMax = 500;

/// Customer notes: trimmed, at most [orderNotesMax] characters (counted in code points).
String? normalizeNotes(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final runes = t.runes.toList();
  return runes.length <= orderNotesMax
      ? t
      : String.fromCharCodes(runes.take(orderNotesMax));
}

/// Coupon codes are compared in upper case without spaces.
String normalizeCoupon(String raw) =>
    raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

/// Everything the order endpoint receives. [fingerprint] identifies the payload for the
/// idempotency lifecycle.
class OrderRequest {
  final String orderType; // pickup | delivery
  final List<({int productId, int quantity})> items;
  final String contactPhone;
  final int? shippingZoneId;
  final String? deliveryAddress;
  final String? customerNotes;
  final String? couponCode;
  const OrderRequest({
    required this.orderType,
    required this.items,
    required this.contactPhone,
    this.shippingZoneId,
    this.deliveryAddress,
    this.customerNotes,
    this.couponCode,
  });

  Map<String, Object?> toBody() => {
        'order_type': orderType,
        'contact_phone': contactPhone,
        'items': [
          for (final i in items)
            {'product_id': i.productId, 'quantity': i.quantity}
        ],
        if (orderType == 'delivery') ...{
          'shipping_zone_id': shippingZoneId,
          'delivery_address': deliveryAddress,
        },
        if (customerNotes != null && customerNotes!.isNotEmpty)
          'customer_notes': customerNotes,
        if (couponCode != null && couponCode!.isNotEmpty)
          'coupon_code': couponCode,
      };

  String get fingerprint => jsonEncode(toBody());
}

/// The server refuses new orders once the customer holds too many unpaid ones (409 with a
/// message, no distinct code). Detected by that message, so the checkout can offer "My orders".
bool isOpenOrdersLimit(Failure f) =>
    f is ConflictFailure && f.message.contains('غير المكتملة');
