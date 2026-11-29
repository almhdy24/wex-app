import '../../app/env.dart';
import '../../core/strings.dart';
import '../../core/utils/product_name.dart';

enum StockStatus { inStock, lowStock, outOfStock, unknown }

StockStatus _stock(String? s) => switch (s) {
      'in_stock' => StockStatus.inStock,
      'low_stock' => StockStatus.lowStock,
      'out_of_stock' => StockStatus.outOfStock,
      _ => StockStatus.unknown,
    };

Map<String, String> _specMap(dynamic raw) {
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
  final Map<String, String> specs;
  final int? compareAtSdg; // old price (deal) when greater than priceSdg
  final List<String> specChips; // server-derived from the spec schema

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
    this.specs = const {},
    this.compareAtSdg,
    this.specChips = const [],
  });

  bool get isDeal => compareAtSdg != null && compareAtSdg! > priceSdg;

  /// Normalized brand/model for display (typo-fixed, title-cased).
  ProductTitle get title => normalizeProductName(name);

  String get thumbUrl => Env.assetUrl(thumbPath ?? imagePath ?? '');

  /// Card image: the server's 4:3 crop, falling back to the thumbnail/original.
  String get cardUrl => Env.assetUrl(cardPath ?? thumbPath ?? imagePath ?? '');
  bool get isOutOfStock => stockStatus == StockStatus.outOfStock;

  factory ProductListItem.fromJson(Map<String, dynamic> j) {
    final img =
        (j['image'] is Map) ? Map<String, dynamic>.from(j['image']) : const {};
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
      specs: _specMap(j['specs']),
      compareAtSdg: (j['compare_at_sdg'] is num)
          ? (j['compare_at_sdg'] as num).round()
          : null,
      specChips: (j['spec_chips'] is List)
          ? [for (final c in j['spec_chips']) c.toString()]
          : const [],
    );
  }
}

class ProductImage {
  final int id;
  final String path;
  final String? thumbPath;
  final bool isPrimary;
  const ProductImage(
      {required this.id,
      required this.path,
      this.thumbPath,
      this.isPrimary = false});

  String get url => Env.assetUrl(path);
  String get thumbUrl => Env.assetUrl(thumbPath ?? path);

  factory ProductImage.fromJson(Map<String, dynamic> j) => ProductImage(
        id: (j['id'] ?? 0) as int,
        path: (j['path'] ?? '').toString(),
        thumbPath: j['thumb_path']?.toString(),
        isPrimary: j['is_primary'] == true,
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
  final Map<String, String> specs;
  final bool isFeatured;
  final String? categoryName;
  final int? categoryId;
  final String? brandName;
  final List<ProductImage> images;
  final List<ProductListItem> accessories;
  final int? compareAtSdg;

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
    this.specs = const {},
    this.isFeatured = false,
    this.categoryName,
    this.categoryId,
    this.brandName,
    this.images = const [],
    this.accessories = const [],
    this.compareAtSdg,
  });

  bool get isDeal => compareAtSdg != null && compareAtSdg! > priceSdg;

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
      specs: specs,
      isFeatured: j['is_featured'] == true,
      categoryName: cat?['name_ar']?.toString(),
      categoryId: cat?['id'] as int?,
      brandName: brand?['name']?.toString(),
      compareAtSdg: (j['compare_at_sdg'] is num)
          ? (j['compare_at_sdg'] as num).round()
          : null,
      images: (j['images'] as List? ?? [])
          .map((e) => ProductImage.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      accessories: (j['accessories'] as List? ?? [])
          .map((e) => ProductListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// Condition label (web getConditionLabel parity; unknown → empty).
String conditionLabel(String condition) => switch (condition) {
      'new' => Ar.condNew,
      'used_imported' => Ar.condUsed,
      'open_box' => Ar.condOpenBox,
      'refurbished' => Ar.condRefurb,
      _ => '',
    };
