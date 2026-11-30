import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/strings.dart';
import '../../../data/models/product.dart';
import '../../../ui/app_toast.dart';
import 'wishlist_controller.dart';

/// Heart toggle for a product (card corner, product screen). 44 px touch target, TalkBack reads
/// the product name and the state. Hidden when the server switches the wishlist flag off.
class WishlistHeart extends ConsumerWidget {
  final ProductListItem product;

  /// Draw a round backing so the heart stays legible on top of a photo.
  final bool onImage;
  const WishlistHeart({super.key, required this.product, this.onImage = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref
        .watch(appConfigProvider.select((s) => s.config.flag('wishlist')))) {
      return const SizedBox.shrink();
    }
    final saved =
        ref.watch(wishlistProvider.select((s) => s.contains(product.id)));
    final name = product.title.full;
    final wex = context.wex;
    return Semantics(
      container: true,
      button: true,
      toggled: saved,
      label: saved ? Ar.wishlistRemove(name) : Ar.wishlistAdd(name),
      excludeSemantics: true,
      child: SizedBox(
        width: 44,
        height: 44,
        child: InkResponse(
          radius: 22,
          onTap: () async {
            unawaited(HapticFeedback.selectionClick());
            final failure =
                await ref.read(wishlistProvider.notifier).toggle(product);
            if (failure != null && context.mounted) {
              AppToast.failure(context, failure);
            }
          },
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: onImage
                      ? wex.surface.withValues(alpha: 0.92)
                      : Colors.transparent,
                  shape: BoxShape.circle),
              child: Icon(saved ? Icons.favorite : Icons.favorite_border,
                  size: 20, color: saved ? wex.danger : wex.text),
            ),
          ),
        ),
      ),
    );
  }
}
