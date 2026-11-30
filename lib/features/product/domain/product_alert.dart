enum AlertType {
  backInStock('back_in_stock'),
  priceDrop('price_drop');

  final String wire;
  const AlertType(this.wire);

  static AlertType? from(String? s) {
    for (final t in AlertType.values) {
      if (t.wire == s) return t;
    }
    return null;
  }
}

class ProductAlert {
  final int id;
  final int productId;
  final AlertType type;
  final int? targetPriceSdg;
  final bool notified;
  const ProductAlert(
      this.id, this.productId, this.type, this.targetPriceSdg, this.notified);

  factory ProductAlert.fromJson(Map<String, Object?> j) => ProductAlert(
        (j['id'] as num?)?.toInt() ?? 0,
        (j['product_id'] as num?)?.toInt() ?? 0,
        AlertType.from(j['type']?.toString()) ?? AlertType.backInStock,
        (j['target_price_sdg'] as num?)?.toInt(),
        j['notified_at'] != null,
      );
}

/// The alert of [type] on [productId] that is still waiting (not yet sent), if any.
ProductAlert? activeAlert(
    List<ProductAlert> all, int productId, AlertType type) {
  for (final a in all) {
    if (a.productId == productId && a.type == type && !a.notified) return a;
  }
  return null;
}

abstract interface class AlertsRepository {
  Future<List<ProductAlert>> list();
  Future<ProductAlert> create(int productId, AlertType type,
      {int? targetPriceSdg});
  Future<void> delete(int id);
}
