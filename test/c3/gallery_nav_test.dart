import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/features/product/presentation/product_gallery.dart';

import 'product_harness.dart';

Finder get _thumbs => find.byKey(const ValueKey('gallery-thumbs'));
Finder get _dots => find.byKey(const ValueKey('gallery-dots'));

void main() {
  test('galleryNav thresholds', () {
    expect(galleryNav(0), GalleryNav.none);
    expect(galleryNav(1), GalleryNav.none);
    expect(galleryNav(2), GalleryNav.thumbs);
    expect(galleryNav(5), GalleryNav.thumbs);
    expect(galleryNav(6), GalleryNav.dots);
    expect(galleryNav(12), GalleryNav.dots);
  });

  for (final n in [2, 3, 5]) {
    testWidgets('$n photos: thumbnails, no dots', (t) async {
      await pumpDetail(t, testProduct(images: n));
      expect(_thumbs, findsOneWidget);
      expect(_dots, findsNothing);
    });
  }

  for (final n in [6, 8]) {
    testWidgets('$n photos: dots only, no thumbnails', (t) async {
      await pumpDetail(t, testProduct(images: n));
      expect(_dots, findsOneWidget);
      expect(_thumbs, findsNothing);
      // one dot per photo
      expect(
          find.descendant(of: _dots, matching: find.byType(AnimatedContainer)),
          findsNWidgets(n));
    });
  }

  testWidgets('one photo: neither', (t) async {
    await pumpDetail(t, testProduct(images: 1));
    expect(_thumbs, findsNothing);
    expect(_dots, findsNothing);
  });
}
