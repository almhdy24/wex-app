/// GET /search/suggestions answer.
class SuggestedProduct {
  final int id;
  final String slug;
  final String name;
  final String type;
  const SuggestedProduct(this.id, this.slug, this.name, this.type);
}

class SuggestedBrand {
  final int id;
  final String name;
  final String slug;
  const SuggestedBrand(this.id, this.name, this.slug);
}

class Suggestions {
  final List<SuggestedProduct> products;
  final List<SuggestedBrand> brands;
  const Suggestions({this.products = const [], this.brands = const []});
  static const empty = Suggestions();
  bool get isEmpty => products.isEmpty && brands.isEmpty;
}

Suggestions parseSuggestions(Object? data) {
  final map = data is Map ? data : const <Object?, Object?>{};
  return Suggestions(
    products: [
      for (final p
          in (map['products'] is List ? map['products'] as List : const []))
        if (p is Map)
          SuggestedProduct(
              (p['id'] as num?)?.toInt() ?? 0,
              (p['slug'] ?? '').toString(),
              (p['name'] ?? '').toString(),
              (p['type'] ?? '').toString())
    ],
    brands: [
      for (final b
          in (map['brands'] is List ? map['brands'] as List : const []))
        if (b is Map)
          SuggestedBrand((b['id'] as num?)?.toInt() ?? 0,
              (b['name'] ?? '').toString(), (b['slug'] ?? '').toString())
    ],
  );
}

abstract interface class SearchRepository {
  Future<Suggestions> suggestions(String query);
}

/// Most recent first, no duplicates (ignoring case and spacing), capped at [max].
List<String> addRecentSearch(List<String> current, String term, {int max = 8}) {
  final t = term.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.length < 2) return current;
  final key = t.toLowerCase();
  return [
    t,
    for (final s in current)
      if (s.toLowerCase() != key) s
  ].take(max).toList();
}
