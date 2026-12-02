import 'package:flutter/material.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../ui/image_viewer.dart';
import '../../../ui/product_image.dart';

/// More photos than this and the thumbnail strip gives way to page dots.
const int kGalleryMaxThumbs = 5;

enum GalleryNav { none, thumbs, dots }

/// One photo: no navigation. Two to [kGalleryMaxThumbs]: thumbnails, no dots. More: dots only.
GalleryNav galleryNav(int count) => count <= 1
    ? GalleryNav.none
    : (count <= kGalleryMaxThumbs ? GalleryNav.thumbs : GalleryNav.dots);

/// Product photo pager (4:3 cover, tap opens the pinch-zoom viewer) with thumbnails or dots.
class ProductGallery extends StatefulWidget {
  final String heroTag;
  final List<String> urls;
  final List<String> fullUrls;
  final List<String> thumbUrls;
  const ProductGallery(
      {super.key,
      required this.heroTag,
      required this.urls,
      required this.fullUrls,
      required this.thumbUrls});

  @override
  State<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<ProductGallery> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    if (urls.isEmpty) {
      return const ProductPhoto(url: '', fit: BoxFit.cover, padding: 0);
    }
    final nav = galleryNav(urls.length);
    return Column(children: [
      AspectRatio(
        aspectRatio: 4 / 3,
        child: PageView.builder(
          controller: _page,
          itemCount: urls.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => openImageViewer(context, widget.fullUrls, i),
            child: ProductPhoto(
                url: urls[i],
                heroTag: i == 0 ? widget.heroTag : null,
                memWidth: 900,
                fit: BoxFit.cover,
                padding: 0),
          ),
        ),
      ),
      if (nav == GalleryNav.thumbs) ...[
        const SizedBox(height: 12),
        SizedBox(
          key: const ValueKey('gallery-thumbs'),
          height: 56,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < widget.thumbUrls.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _page.animateToPage(i,
                      duration: Motion.base, curve: Curves.easeOutCubic),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.control),
                      border: Border.all(
                          color:
                              i == _index ? context.wex.text : context.wex.line,
                          width: i == _index ? 2 : 1),
                    ),
                    child: ProductPhoto(
                        url: widget.thumbUrls[i],
                        aspectRatio: 1,
                        fit: BoxFit.cover,
                        padding: 0,
                        memWidth: 160),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ],
      if (nav == GalleryNav.dots) ...[
        const SizedBox(height: 12),
        Row(
            key: const ValueKey('gallery-dots'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < urls.length; i++)
                AnimatedContainer(
                  duration: Motion.base,
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  height: 3,
                  width: i == _index ? 20 : 6,
                  decoration: BoxDecoration(
                    color: i == _index ? context.wex.text : context.wex.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ]),
      ],
    ]);
  }
}
