/// Server-computed cart summary (POST /cart/quote). The same pricing path as order creation.
class CartQuote {
  final int subtotal;
  final int discount;
  final int deliveryFee;
  final int total;
  final Set<int> unavailableProductIds;
  const CartQuote({
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.total,
    this.unavailableProductIds = const {},
  });

  factory CartQuote.fromJson(Map<String, dynamic> j) => CartQuote(
        subtotal: (j['subtotal_sdg'] as num? ?? 0).round(),
        discount: (j['discount_sdg'] as num? ?? 0).round(),
        deliveryFee: (j['delivery_fee_sdg'] as num? ?? 0).round(),
        total: (j['total_sdg'] as num? ?? 0).round(),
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
  const QuoteArgs(this.items, {this.deliveryType = 'pickup', this.zoneId});

  @override
  bool operator ==(Object other) =>
      other is QuoteArgs &&
      other.deliveryType == deliveryType &&
      other.zoneId == zoneId &&
      other._k == _k;
  @override
  int get hashCode => Object.hash(_k, deliveryType, zoneId);
  String get _k => items.map((i) => '${i.productId}:${i.quantity}').join(',');
}

/// Totals shown on screen: the server quote when it has arrived, otherwise the local estimate.
class CartTotals {
  final int subtotal, discount, deliveryFee, total;
  final bool fromServer;
  const CartTotals(this.subtotal, this.discount, this.deliveryFee, this.total,
      this.fromServer);

  factory CartTotals.resolve(
      {required int localSubtotal,
      required int discountPercent,
      required int localFee,
      CartQuote? quote}) {
    if (quote != null) {
      return CartTotals(
          quote.subtotal, quote.discount, quote.deliveryFee, quote.total, true);
    }
    final d = (localSubtotal * discountPercent / 100).round();
    return CartTotals(
        localSubtotal, d, localFee, localSubtotal - d + localFee, false);
  }
}
