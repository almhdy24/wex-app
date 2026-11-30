/// Selection inside one spec facet: a set of option values (select, multiselect, boolean) or a
/// numeric range (number, range fields).
class SpecSelection {
  final Set<String> values;
  final num? min;
  final num? max;
  const SpecSelection({this.values = const {}, this.min, this.max});

  bool get isEmpty => values.isEmpty && min == null && max == null;
  bool get isRange => min != null || max != null;

  @override
  bool operator ==(Object other) =>
      other is SpecSelection &&
      other.min == min &&
      other.max == max &&
      other.values.length == values.length &&
      other.values.containsAll(values);

  @override
  int get hashCode => Object.hash(min, max, Object.hashAllUnordered(values));
}

/// Active filter shown as a removable chip. [id] is what [CatalogQuery.without] understands.
class ActiveFilter {
  final String id;
  final String kind; // brand | condition | price | stock | spec
  final String? specKey;
  final String? value;
  const ActiveFilter(this.id, this.kind, {this.specKey, this.value});
}

const catalogSorts = ['newest', 'price_asc', 'price_desc', 'featured'];

/// Everything that decides which products the store shows. URL-free: the notifier owns it and
/// [listParams] / [filterParams] turn it into the API query.
class CatalogQuery {
  final String search;
  final String? type; // laptop | phone | accessory
  final String? brand; // slug
  final String? condition;
  final int? minPriceSdg;
  final int? maxPriceSdg;
  final bool inStock;
  final String sort;
  final Map<String, SpecSelection> spec;

  const CatalogQuery({
    this.search = '',
    this.type,
    this.brand,
    this.condition,
    this.minPriceSdg,
    this.maxPriceSdg,
    this.inStock = false,
    this.sort = 'newest',
    this.spec = const {},
  });

  CatalogQuery copyWith({
    String? search,
    String? type,
    bool clearType = false,
    String? brand,
    bool clearBrand = false,
    String? condition,
    bool clearCondition = false,
    int? minPriceSdg,
    int? maxPriceSdg,
    bool clearPrice = false,
    bool? inStock,
    String? sort,
    Map<String, SpecSelection>? spec,
  }) =>
      CatalogQuery(
        search: search ?? this.search,
        type: clearType ? null : (type ?? this.type),
        brand: clearBrand ? null : (brand ?? this.brand),
        condition: clearCondition ? null : (condition ?? this.condition),
        minPriceSdg: clearPrice ? null : (minPriceSdg ?? this.minPriceSdg),
        maxPriceSdg: clearPrice ? null : (maxPriceSdg ?? this.maxPriceSdg),
        inStock: inStock ?? this.inStock,
        sort: sort ?? this.sort,
        spec: spec ?? this.spec,
      );

  /// Filters only (search/type stay): used by "clear all".
  CatalogQuery clearFilters() =>
      CatalogQuery(search: search, type: type, sort: sort);

  /// Replaces the filter part with [other]'s, keeping search, type and sort.
  CatalogQuery withFiltersFrom(CatalogQuery other) => CatalogQuery(
        search: search,
        type: type,
        sort: sort,
        brand: other.brand,
        condition: other.condition,
        minPriceSdg: other.minPriceSdg,
        maxPriceSdg: other.maxPriceSdg,
        inStock: other.inStock,
        spec: other.spec,
      );

  bool get hasPrice => minPriceSdg != null || maxPriceSdg != null;

  List<ActiveFilter> get activeFilters => [
        if (brand != null) ActiveFilter('brand', 'brand', value: brand),
        if (condition != null)
          ActiveFilter('condition', 'condition', value: condition),
        if (hasPrice) const ActiveFilter('price', 'price'),
        if (inStock) const ActiveFilter('stock', 'stock'),
        for (final e in spec.entries)
          if (e.value.isRange)
            ActiveFilter('spec:${e.key}', 'spec', specKey: e.key)
          else
            for (final v in (e.value.values.toList()..sort()))
              ActiveFilter('spec:${e.key}:$v', 'spec',
                  specKey: e.key, value: v),
      ];

  int get activeCount => activeFilters.length;

  /// The query without the filter [id] (an [ActiveFilter.id]).
  CatalogQuery without(String id) {
    if (id == 'brand') return copyWith(clearBrand: true);
    if (id == 'condition') return copyWith(clearCondition: true);
    if (id == 'price') return copyWith(clearPrice: true);
    if (id == 'stock') return copyWith(inStock: false);
    if (id.startsWith('spec:')) {
      final parts = id.split(':');
      final key = parts[1];
      final cur = spec[key];
      final next = {...spec};
      if (cur == null || cur.isRange || parts.length < 3) {
        next.remove(key);
      } else {
        final vals = {...cur.values}..remove(parts.sublist(2).join(':'));
        if (vals.isEmpty) {
          next.remove(key);
        } else {
          next[key] = SpecSelection(values: vals);
        }
      }
      return copyWith(spec: next);
    }
    return this;
  }

  /// Parameters shared by GET /products and GET /products/facets (no sort, no paging).
  List<MapEntry<String, String>> filterParams() {
    final out = <MapEntry<String, String>>[];
    void add(String k, Object? v) => out.add(MapEntry(k, v.toString()));
    if (search.trim().isNotEmpty) add('q', search.trim());
    if (type != null) add('type', type);
    if (brand != null) add('brand', brand);
    if (condition != null) add('condition', condition);
    if (minPriceSdg != null) add('min_price_sdg', minPriceSdg);
    if (maxPriceSdg != null) add('max_price_sdg', maxPriceSdg);
    if (inStock) add('in_stock', 1);
    final keys = spec.keys.toList()..sort();
    for (final k in keys) {
      final s = spec[k]!;
      if (s.isEmpty) continue;
      if (s.isRange) {
        if (s.min != null) add('spec[$k][min]', s.min);
        if (s.max != null) add('spec[$k][max]', s.max);
      } else {
        for (final v in (s.values.toList()..sort())) {
          add('spec[$k][]', v);
        }
      }
    }
    return out;
  }

  /// GET /products query string in cursor mode (`limit` switches the API to cursor paging).
  String listQuery({String? cursor, int limit = 20}) => encodeQuery([
        ...filterParams(),
        MapEntry('sort', sort),
        MapEntry('limit', '$limit'),
        if (cursor != null) MapEntry('cursor', cursor),
      ]);

  String facetsQuery() => encodeQuery(filterParams());

  @override
  bool operator ==(Object other) =>
      other is CatalogQuery &&
      other.facetsQuery() == facetsQuery() &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(facetsQuery(), sort);
}

/// `a=1&b=2` with every key and value percent-encoded (brackets in spec keys included).
String encodeQuery(List<MapEntry<String, String>> params) => params
    .map((e) =>
        '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
    .join('&');
