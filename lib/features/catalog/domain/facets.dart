class FacetOption {
  final String value;
  final String label;
  final int count;
  const FacetOption(this.value, this.label, this.count);
}

class FacetBucket {
  final num min;
  final num max;
  final int count;
  const FacetBucket(this.min, this.max, this.count);
}

/// One filterable spec field with what is available under the current selection.
class FacetField {
  final String key;
  final String label;
  final String type; // select | multiselect | boolean | number | range
  final String? unit;
  final String group;
  final List<FacetOption> options;
  final List<FacetBucket> buckets;
  const FacetField({
    required this.key,
    required this.label,
    required this.type,
    this.unit,
    this.group = 'extra',
    this.options = const [],
    this.buckets = const [],
  });

  bool get isRange => type == 'number' || type == 'range';
  bool get usable => isRange ? buckets.isNotEmpty : options.isNotEmpty;

  String? optionLabel(String value) {
    for (final o in options) {
      if (o.value == value) return o.label;
    }
    return null;
  }
}

class Facets {
  final int total;
  final List<FacetField> fields;
  const Facets(this.total, this.fields);
  static const empty = Facets(0, []);

  FacetField? field(String key) {
    for (final f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }
}

num _num(Object? v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// Parses GET /products/facets `data`: `{total, facets:[{key,label,type,unit,group,options|range}]}`.
Facets parseFacets(Object? data) {
  final map = data is Map ? data : const <Object?, Object?>{};
  final fields = <FacetField>[];
  for (final f in (map['facets'] is List ? map['facets'] as List : const [])) {
    if (f is! Map) continue;
    final range = f['range'] is Map ? f['range'] as Map : null;
    final field = FacetField(
      key: (f['key'] ?? '').toString(),
      label: (f['label'] ?? '').toString(),
      type: (f['type'] ?? 'select').toString(),
      unit: f['unit']?.toString(),
      group: (f['group'] ?? 'extra').toString(),
      options: [
        for (final o
            in (f['options'] is List ? f['options'] as List : const []))
          if (o is Map)
            FacetOption(
                (o['value'] ?? '').toString(),
                (o['label'] ?? o['value'] ?? '').toString(),
                _num(o['count']).toInt())
      ],
      buckets: [
        for (final b in (range?['buckets'] is List
            ? range!['buckets'] as List
            : const []))
          if (b is Map)
            FacetBucket(
                _num(b['min']), _num(b['max']), _num(b['count']).toInt())
      ],
    );
    if (field.key.isNotEmpty && field.usable) fields.add(field);
  }
  return Facets(_num(map['total']).toInt(), fields);
}
