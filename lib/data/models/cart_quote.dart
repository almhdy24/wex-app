/// `coupon` block of a quote: `{valid, code, type, discount_sdg, message}`.
class CouponResult {
  final bool valid;
  final String code;
  final String? type; // percent | fixed
  final int discountSdg;

  /// Why the coupon cannot be used (Arabic, from the server); null when valid.
  final String? message;
  const CouponResult(
      {required this.valid,
      required this.code,
      this.type,
      this.discountSdg = 0,
      this.message});

  factory CouponResult.fromJson(Map<String, Object?> j) => CouponResult(
        valid: j['valid'] == true,
        code: (j['code'] ?? '').toString(),
        type: j['type']?.toString(),
        discountSdg: (j['discount_sdg'] as num? ?? 0).round(),
        message: j['message']?.toString(),
      );
}

/// Server-computed cart summary (POST /cart/quote). The same pricing path as order creation.
class CartQuote {
  final int subtotal;
  final int discount;
  final int deliveryFee;
  final int total;
  final Set<int> unavailableProductIds;
  final int couponDiscount;
  final CouponResult? coupon;
  const CartQuote({
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.total,
    this.unavailableProductIds = const {},
    this.couponDiscount = 0,
    this.coupon,
  });

  factory CartQuote.fromJson(Map<String, dynamic> j) => CartQuote(
        subtotal: (j['subtotal_sdg'] as num? ?? 0).round(),
        discount: (j['discount_sdg'] as num? ?? 0).round(),
        deliveryFee: (j['delivery_fee_sdg'] as num? ?? 0).round(),
        total: (j['total_sdg'] as num? ?? 0).round(),
        couponDiscount: (j['coupon_discount_sdg'] as num? ?? 0).round(),
        coupon: j['coupon'] is Map
            ? CouponResult.fromJson(
                Map<String, Object?>.from(j['coupon'] as Map))
            : null,
        unavailableProductIds: {
          for (final l in (j['items'] as List? ?? const []))
            if (l is Map && l['available'] == false)
              (l['product_id'] as num).toInt(),
        },
      );
}

/// Query key for the quote provider: equal carts give equal keys, so edits re-quote and re-renders do not.
class QuoteArgs {
  final List<({int productId, int quantity})> items;
  final String deliveryType;
  final int? zoneId;
  final String? couponCode;
  const QuoteArgs(this.items,
      {this.deliveryType = 'pickup', this.zoneId, this.couponCode});

  @override
  bool operator ==(Object other) =>
      other is QuoteArgs &&
      other.deliveryType == deliveryType &&
      other.zoneId == zoneId &&
      other.couponCode == couponCode &&
      other._k == _k;
  @override
  int get hashCode => Object.hash(_k, deliveryType, zoneId, couponCode);
  String get _k => items.map((i) => '${i.productId}:${i.quantity}').join(',');
}

/// Totals shown on screen: the server quote when it has arrived, otherwise the local estimate.
class CartTotals {
  final int subtotal, discount, deliveryFee, total;
  final bool fromServer;

  /// Coupon discount (0 without a valid coupon); only the server knows it.
  final int couponDiscount;
  const CartTotals(this.subtotal, this.discount, this.deliveryFee, this.total,
      this.fromServer,
      {this.couponDiscount = 0});

  factory CartTotals.resolve(
      {required int localSubtotal,
      required int discountPercent,
      int priceRoundingStep = 1,
      required int localFee,
      CartQuote? quote}) {
    if (quote != null) {
      return CartTotals(
          quote.subtotal, quote.discount, quote.deliveryFee, quote.total, true,
          couponDiscount: quote.couponDiscount);
    }
    // Estimate only. PricingService rounds the discounted subtotal, half up.
    final step = priceRoundingStep > 0 ? priceRoundingStep : 1;
    final after = localSubtotal * (100 - discountPercent.clamp(0, 100)) ~/ 100;
    final rounded = (2 * after + step) ~/ (2 * step) * step;
    final d = discountPercent <= 0
        ? 0
        : (localSubtotal - rounded).clamp(0, localSubtotal);
    return CartTotals(
        localSubtotal, d, localFee, localSubtotal - d + localFee, false);
  }
}
