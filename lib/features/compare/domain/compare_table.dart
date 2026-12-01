import '../../../core/strings.dart';
import '../../../data/models/product.dart';

/// Marker shown for a spec the product does not have.
const compareMissing = '—';

class CompareRow {
  final String key;
  final String label;
  final String group;
  final String? unit;

  /// One entry per product, same order as [CompareTable.products]; null = not set.
  final List<String?> values;

  /// True when at least two products show different text for this row.
  final bool different;
  const CompareRow({
    required this.key,
    required this.label,
    required this.group,
    required this.values,
    required this.different,
    this.unit,
  });
}

class CompareProduct {
  final ProductListItem item;
  final String? brand;
  const CompareProduct(this.item, this.brand);
}

class CompareTable {
  final List<CompareProduct> products;
  final List<CompareRow> rows;
  const CompareTable(this.products, this.rows);

  List<CompareRow> get differingRows => [
        for (final r in rows)
          if (r.different) r
      ];

  /// Cheapest product (by price), or null when there are fewer than two.
  int? get cheapestIndex {
    if (products.length < 2) return null;
    var best = 0;
    for (var i = 1; i < products.length; i++) {
      if (products[i].item.priceSdg < products[best].item.priceSdg) best = i;
    }
    final ties = products
        .where((p) => p.item.priceSdg == products[best].item.priceSdg)
        .length;
    return ties > 1 ? null : best;
  }
}

String _norm(String? v) => (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

/// True when the cells of one row are not all the same text. Empty counts as "not set": a row
/// where one product has no value and another has one is a difference.
bool rowDiffers(List<String?> values) {
  if (values.length < 2) return false;
  return values.map(_norm).toSet().length > 1;
}

/// Display value for a cell.
String cellText(String? v) => _norm(v).isEmpty ? compareMissing : _norm(v);

/// Builds a row list with `different` computed here (the server flag is not trusted for
/// highlighting: it is cheap to recompute and keeps the screen consistent with what it shows).
List<CompareRow> withDifferences(List<CompareRow> rows) => [
      for (final r in rows)
        CompareRow(
          key: r.key,
          label: r.label,
          group: r.group,
          unit: r.unit,
          values: r.values,
          different: rowDiffers(r.values),
        )
    ];

/// Parses GET /products/compare `data`: `{products:[...], rows:[{key,label,group,unit,values}]}`.
CompareTable parseCompareTable(Object? data) {
  final map = data is Map ? data : const <Object?, Object?>{};
  final products = [
    for (final p
        in (map['products'] is List ? map['products'] as List : const []))
      if (p is Map)
        CompareProduct(ProductListItem.fromJson(Map<String, Object?>.from(p)),
            p['brand']?.toString())
  ];
  final rows = <CompareRow>[
    for (final r in (map['rows'] is List ? map['rows'] as List : const []))
      if (r is Map)
        CompareRow(
          key: (r['key'] ?? '').toString(),
          label: (r['label'] ?? '').toString(),
          group: (r['group'] ?? 'extra').toString(),
          unit: r['unit']?.toString(),
          values: [
            for (var i = 0; i < products.length; i++)
              (r['values'] is List && i < (r['values'] as List).length)
                  ? (r['values'] as List)[i]?.toString()
                  : null
          ],
          different: false,
        )
  ];
  return CompareTable(products, withDifferences(rows));
}

/// The "condition" row every comparison starts with (the API rows only carry spec fields).
CompareRow conditionRow(List<CompareProduct> products) {
  final values = [
    for (final p in products)
      _joinNonEmpty([
        conditionLabel(p.item.condition),
        if (p.item.condition != 'new')
          conditionChipLabel(p.item.condition, p.item.conditionGrade),
      ])
  ];
  return CompareRow(
    key: 'condition',
    label: Ar.compareConditionRow,
    group: 'basic',
    values: values,
    different: rowDiffers(values),
  );
}

String? _joinNonEmpty(List<String> parts) {
  final kept = [
    for (final p in parts)
      if (p.trim().isNotEmpty) p
  ];
  return kept.isEmpty ? null : kept.join(' - ');
}
