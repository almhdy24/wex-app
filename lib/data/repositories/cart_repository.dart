import '../../core/network/api_client.dart';
import '../models/cart_quote.dart';

class CartRepository {
  final ApiClient api;
  CartRepository(this.api);

  Future<CartQuote> quote(QuoteArgs a) async {
    final env = await api.post('/cart/quote', body: {
      'items': [
        for (final i in a.items)
          {'product_id': i.productId, 'quantity': i.quantity}
      ],
      'delivery_type': a.deliveryType,
      if (a.zoneId != null) 'shipping_zone_id': a.zoneId,
      if (a.couponCode != null) 'coupon_code': a.couponCode,
    });
    return CartQuote.fromJson(Map<String, dynamic>.from(env.data as Map));
  }

  /// POST /coupons/validate (signed in): the server-authoritative check, including the per-user
  /// limit. A coupon that cannot be used answers 422 with `fields.coupon_code`.
  Future<CartQuote> validateCoupon(String code, QuoteArgs a) async {
    final env = await api.post('/coupons/validate', body: {
      'code': code,
      'items': [
        for (final i in a.items)
          {'product_id': i.productId, 'quantity': i.quantity}
      ],
      'order_type': a.deliveryType,
      if (a.zoneId != null) 'shipping_zone_id': a.zoneId,
    });
    return CartQuote.fromJson(Map<String, dynamic>.from(env.data as Map));
  }
}
