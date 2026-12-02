import '../../app/env.dart';

/// WebP variants of a product image as sent by the API (`variants`: w480, w960, w1600,
/// card_webp, all relative paths). Rows that were never backfilled have none: every getter then
/// falls back to the JPEG paths, so callers never branch.
class ImageVariants {
  final String? w480;
  final String? w960;
  final String? w1600;
  final String? cardWebp;
  const ImageVariants({this.w480, this.w960, this.w1600, this.cardWebp});

  static const none = ImageVariants();

  bool get isEmpty =>
      w480 == null && w960 == null && w1600 == null && cardWebp == null;

  factory ImageVariants.fromJson(Object? raw) {
    if (raw is! Map) return none;
    String? pick(String k) {
      final v = raw[k];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return ImageVariants(
      w480: pick('w480'),
      w960: pick('w960'),
      w1600: pick('w1600'),
      cardWebp: pick('card_webp'),
    );
  }

  Map<String, String> toJson() => {
        if (w480 != null) 'w480': w480!,
        if (w960 != null) 'w960': w960!,
        if (w1600 != null) 'w1600': w1600!,
        if (cardWebp != null) 'card_webp': cardWebp!,
      };
}

/// One image with every path the API knows, and the right URL for each use.
/// Order of preference mirrors the web store (`imageSources`).
class ImageRef {
  final String path;
  final String? thumbPath;
  final String? cardPath;
  final ImageVariants variants;
  const ImageRef({
    this.path = '',
    this.thumbPath,
    this.cardPath,
    this.variants = ImageVariants.none,
  });

  factory ImageRef.fromJson(Map<String, Object?> j) => ImageRef(
        path: (j['path'] ?? '').toString(),
        thumbPath: j['thumb_path']?.toString(),
        cardPath: j['card_path']?.toString(),
        variants: ImageVariants.fromJson(j['variants']),
      );

  Map<String, Object?> toJson() => {
        'path': path,
        if (thumbPath != null) 'thumb_path': thumbPath,
        if (cardPath != null) 'card_path': cardPath,
        if (!variants.isEmpty) 'variants': variants.toJson(),
      };

  String _first(List<String?> candidates) {
    for (final c in candidates) {
      if (c != null && c.isNotEmpty) return Env.assetUrl(c);
    }
    return '';
  }

  /// Data saver (Account setting, set by DataSaverController): every use asks for the smallest
  /// variant the API has. Read at build time, so it applies to the next screen or reload.
  static bool dataSaver = false;

  String get _smallest => _first([variants.w480, thumbPath, cardPath, path]);

  /// 4:3 card crop.
  String get card => dataSaver
      ? _smallest
      : _first([variants.cardWebp, cardPath, variants.w480, path, thumbPath]);

  /// Small tile (thumbnails, cart lines).
  String get thumb => _first([variants.w480, thumbPath, path]);

  /// Gallery page.
  String get display => dataSaver
      ? _smallest
      : _first([variants.w960, variants.w1600, path, thumbPath]);

  /// Full-screen viewer.
  String get full =>
      dataSaver ? _smallest : _first([variants.w1600, path, thumbPath]);
}
