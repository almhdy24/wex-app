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
/// Hit box and circle of the heart, and the gap the circle keeps from the photo edge.
const double kHeartHitSize = 44;
const double kHeartDiameter = 32;
const double kHeartImageInset = 8;

/// Offset for a Positioned heart so its circle sits [kHeartImageInset] from the photo edge.
const double kHeartPositionOffset =
    kHeartImageInset - (kHeartHitSize - kHeartDiameter) / 2;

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
        width: kHeartHitSize,
        height: kHeartHitSize,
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
              key: const ValueKey('wishlist-heart-circle'),
              width: kHeartDiameter,
              height: kHeartDiameter,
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
