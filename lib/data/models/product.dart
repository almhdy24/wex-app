import '../../app/env.dart';
import '../../core/strings.dart';
import '../../core/utils/product_name.dart';
import 'image_variants.dart';

enum StockStatus { inStock, lowStock, outOfStock, unknown }

StockStatus _stock(String? s) => switch (s) {
      'in_stock' => StockStatus.inStock,
      'low_stock' => StockStatus.lowStock,
      'out_of_stock' => StockStatus.outOfStock,
      _ => StockStatus.unknown,
    };

Map<String, String> _specMap(Object? raw) {
  final out = <String, String>{};
  if (raw is Map) {
    raw.forEach((k, v) {
      final value = v?.toString() ?? '';
      if (value.isNotEmpty) out[k.toString()] = value;
    });
  }
  return out;
}

/// Catalog list item (PublicProductPresenter::presentListItem).
class ProductListItem {
  final int id;
  final String slug;
  final String type; // laptop | phone | accessory
  final String name;
  final String? shortDescription;
  final String condition; // new | used_imported
  final int priceSdg;
  final StockStatus stockStatus;
  final bool isFeatured;
  final String? thumbPath;
  final String? imagePath;
  final String? cardPath; // 640x480 4:3 cover crop from the server
  final ImageVariants variants;
  final Map<String, String> specs;
  final int? compareAtSdg; // old price (deal) when greater than priceSdg
  final List<String> specChips; // server-derived from the spec schema

  /// Units left when the API sends it (stock_qty / stock_quantity); null when unknown.
  final int? stockQty;

  /// new | A | B | C when the API sends it on list items; null otherwise.
  final String? conditionGrade;

  const ProductListItem({
    required this.id,
    required this.slug,
    required this.type,
    required this.name,
    this.shortDescription,
    required this.condition,
    required this.priceSdg,
    required this.stockStatus,
    this.isFeatured = false,
    this.thumbPath,
    this.imagePath,
    this.cardPath,
    this.variants = ImageVariants.none,
    this.specs = const {},
    this.compareAtSdg,
    this.specChips = const [],
    this.stockQty,
    this.conditionGrade,
  });

  ImageRef get imageRef => ImageRef(
      path: imagePath ?? '',
      thumbPath: thumbPath,
      cardPath: cardPath,
      variants: variants);

  bool get isDeal => compareAtSdg != null && compareAtSdg! > priceSdg;

  /// Normalized brand/model for display (typo-fixed, title-cased).
  ProductTitle get title => normalizeProductName(name);

  String get thumbUrl => imageRef.thumb;

  /// Card image: the server's 4:3 crop, falling back to the thumbnail/original.
  String get cardUrl => imageRef.card;
  bool get isOutOfStock => stockStatus == StockStatus.outOfStock;

  /// Same shape the API sends, so a saved item reads back through [fromJson].
  Map<String, Object?> toJson() => {
        'id': id,
        'slug': slug,
        'type': type,
        'name': name,
        if (shortDescription != null) 'short_description': shortDescription,
        'condition': condition,
        'price_sdg': priceSdg,
        if (compareAtSdg != null) 'compare_at_sdg': compareAtSdg,
        'stock_status': switch (stockStatus) {
          StockStatus.inStock => 'in_stock',
          StockStatus.lowStock => 'low_stock',
          StockStatus.outOfStock => 'out_of_stock',
          StockStatus.unknown => '',
        },
        'is_featured': isFeatured,
        'spec_chips': specChips,
        if (stockQty != null) 'stock_qty': stockQty,
        if (conditionGrade != null) 'condition_grade': conditionGrade,
        'image': imageRef.toJson(),
      };

  factory ProductListItem.fromJson(Map<String, Object?> j) {
    final img = (j['image'] is Map)
        ? Map<String, Object?>.from(j['image'] as Map)
        : const <String, Object?>{};
    return ProductListItem(
      id: (j['id'] ?? 0) as int,
      slug: (j['slug'] ?? '').toString(),
      type: (j['type'] ?? 'laptop').toString(),
      name: (j['name'] ?? '').toString(),
      shortDescription: j['short_description']?.toString(),
      condition: (j['condition'] ?? '').toString(),
      priceSdg: ((j['price_sdg'] ?? 0) as num).round(),
      stockStatus: _stock(j['stock_status']?.toString()),
      isFeatured: j['is_featured'] == true,
      thumbPath: (j['thumb_url'] ?? img['thumb_path'])?.toString(),
      imagePath: (j['primary_image'] ?? img['path'])?.toString(),
      cardPath: img['card_path']?.toString(),
      variants: ImageVariants.fromJson(img['variants']),
      specs: _specMap(j['specs']),
      compareAtSdg: (j['compare_at_sdg'] is num)
          ? (j['compare_at_sdg'] as num).round()
          : null,
      specChips: (j['spec_chips'] is List)
          ? [for (final c in j['spec_chips'] as List) c.toString()]
          : const [],
      stockQty: _qty(j['stock_qty'] ?? j['stock_quantity']),
      conditionGrade: _nonEmpty(j['condition_grade']),
    );
  }
}

class ProductImage {
  final int id;
  final String path;
  final String? thumbPath;
  final bool isPrimary;
  final ImageRef ref;
  const ProductImage(
      {required this.id,
      required this.path,
      this.thumbPath,
      this.isPrimary = false,
      this.ref = const ImageRef()});

  String get url => Env.assetUrl(path);
  String get thumbUrl =>
      ref.thumb.isNotEmpty ? ref.thumb : Env.assetUrl(thumbPath ?? path);

  /// Gallery page (w960 WebP, JPEG fallback) and full-screen (w1600) URLs.
  String get displayUrl => ref.display.isNotEmpty ? ref.display : url;
  String get fullUrl => ref.full.isNotEmpty ? ref.full : url;

  factory ProductImage.fromJson(Map<String, dynamic> j) => ProductImage(
        id: (j['id'] ?? 0) as int,
        path: (j['path'] ?? '').toString(),
        thumbPath: j['thumb_path']?.toString(),
        isPrimary: j['is_primary'] == true,
        ref: ImageRef.fromJson(Map<String, Object?>.from(j)),
      );
}

/// Product detail (PublicProductPresenter::presentDetail).
class ProductDetail {
  final int id;
  final String slug;
  final String type;
  final String name;
  final String? shortDescription;
  final String? description;
  final String condition;
  final int priceSdg;
  final StockStatus stockStatus;
  final String? warrantyText;
  final String? conditionGrade; // new | A | B | C
  final int? warrantyDays;
  final List<String> includedItems;
  final Map<String, String> specs;
  final bool isFeatured;
  final String? categoryName;
  final int? categoryId;
  final String? brandName;
  final List<ProductImage> images;
  final List<ProductListItem> accessories;
  final int? compareAtSdg;
  final int? stockQty;

  const ProductDetail({
    required this.id,
    required this.slug,
    required this.type,
    required this.name,
    this.shortDescription,
    this.description,
    required this.condition,
    required this.priceSdg,
    required this.stockStatus,
    this.warrantyText,
    this.conditionGrade,
    this.warrantyDays,
    this.includedItems = const [],
    this.specs = const {},
    this.isFeatured = false,
    this.categoryName,
    this.categoryId,
    this.brandName,
    this.images = const [],
    this.accessories = const [],
    this.compareAtSdg,
    this.stockQty,
  });

  bool get isDeal => compareAtSdg != null && compareAtSdg! > priceSdg;

  /// Compact form for wishlists, compare and recently viewed.
  ProductListItem toListItem() => ProductListItem(
        id: id,
        slug: slug,
        type: type,
        name: name,
        shortDescription: shortDescription,
        condition: condition,
        priceSdg: priceSdg,
        stockStatus: stockStatus,
        isFeatured: isFeatured,
        imagePath: images.isEmpty ? null : images.first.path,
        thumbPath: images.isEmpty ? null : images.first.thumbPath,
        cardPath: images.isEmpty ? null : images.first.ref.cardPath,
        variants:
            images.isEmpty ? ImageVariants.none : images.first.ref.variants,
        compareAtSdg: compareAtSdg,
        stockQty: stockQty,
        conditionGrade: conditionGrade,
      );

  ProductTitle get title => normalizeProductName(name);

  bool get isOutOfStock => stockStatus == StockStatus.outOfStock;

  factory ProductDetail.fromJson(Map<String, dynamic> j) {
    final cat = (j['category'] is Map)
        ? Map<String, dynamic>.from(j['category'])
        : null;
    final brand =
        (j['brand'] is Map) ? Map<String, dynamic>.from(j['brand']) : null;
    final specsRaw = j['specs'];
    final specs = <String, String>{};
    if (specsRaw is Map) {
      specsRaw.forEach((k, v) => specs[k.toString()] = v.toString());
    }
    return ProductDetail(
      id: (j['id'] ?? 0) as int,
      slug: (j['slug'] ?? '').toString(),
      type: (j['type'] ?? 'laptop').toString(),
      name: (j['name'] ?? '').toString(),
      shortDescription: j['short_description']?.toString(),
      description: j['description']?.toString(),
      condition: (j['condition'] ?? '').toString(),
      priceSdg: ((j['price_sdg'] ?? 0) as num).round(),
      stockStatus: _stock(j['stock_status']?.toString()),
      warrantyText: j['warranty_text']?.toString(),
      conditionGrade: _nonEmpty(j['condition_grade']),
      warrantyDays: j['warranty_days'] is num && (j['warranty_days'] as num) > 0
          ? (j['warranty_days'] as num).round()
          : null,
      includedItems: [
        if (j['included_items'] is List)
          for (final i in j['included_items'] as List)
            if (i.toString().trim().isNotEmpty) i.toString().trim()
      ],
      specs: specs,
      isFeatured: j['is_featured'] == true,
      categoryName: cat?['name_ar']?.toString(),
      categoryId: cat?['id'] as int?,
      brandName: brand?['name']?.toString(),
      compareAtSdg: (j['compare_at_sdg'] is num)
          ? (j['compare_at_sdg'] as num).round()
          : null,
      stockQty: _qty(j['stock_qty'] ?? j['stock_quantity']),
      images: (j['images'] as List? ?? [])
          .map((e) => ProductImage.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      accessories: (j['accessories'] as List? ?? [])
          .map((e) => ProductListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

int? _qty(Object? v) => v is num && v >= 0 ? v.round() : null;

String? _nonEmpty(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

/// Condition label (web getConditionLabel parity; unknown → empty).
String conditionLabel(String condition) => switch (condition) {
      'new' => Ar.condNew,
      'used_imported' => Ar.condUsed,
      'open_box' => Ar.condOpenBox,
      'refurbished' => Ar.condRefurb,
      _ => '',
    };

/// Chip text for a product: grade first (new / A / B / C), else the plain condition when it is
/// "new". Used items without a grade get no chip (the fixed "used imported" tag is gone).
String conditionChipLabel(String condition, String? grade) {
  final g = switch (grade) {
    'new' => Ar.condNew,
    'A' => Ar.gradeA,
    'B' => Ar.gradeB,
    'C' => Ar.gradeC,
    _ => '',
  };
  if (g.isNotEmpty) return g;
  return condition == 'new' ? Ar.condNew : '';
}
