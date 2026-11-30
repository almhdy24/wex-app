import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/models/promotion.dart';
import '../../ui/app_banner.dart';
import '../../ui/icons.dart';
import '../app_gate/banner_dismissals.dart';
import 'promo_actions.dart';

/// The cart_promo placement as an AppBanner (above the cart's sticky bar). One promo at a
/// time; closing it hides that promo id for a day. Renders nothing without a promo or text.
class CartPromoBanner extends ConsumerStatefulWidget {
  const CartPromoBanner({super.key});
  @override
  ConsumerState<CartPromoBanner> createState() => _CartPromoBannerState();
}

class _CartPromoBannerState extends ConsumerState<CartPromoBanner> {
  Timer? _viewTimer;

  @override
  void dispose() {
    _viewTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(promotionsProvider('cart_promo')).valueOrNull ??
        const <Promotion>[];
    final dismissals = ref.watch(bannerDismissalsProvider.notifier);
    ref.watch(bannerDismissalsProvider);
    final p =
        list.where((e) => !dismissals.isDismissed('promo-${e.id}')).firstOrNull;
    if (p == null) return const SizedBox.shrink();
    _viewTimer ??= Timer(const Duration(seconds: 1), () {
      if (mounted) recordPromoView(ref, p);
    });
    return AppBanner(
      tone: BannerTone.info,
      icon: LucideIcons.tag,
      title: p.title,
      body: p.subtitle,
      actionLabel: p.ctaLabel,
      onAction:
          p.ctaLabel == null ? null : () => handlePromoTap(context, ref, p),
      onClose: () => unawaited(ref
          .read(bannerDismissalsProvider.notifier)
          .dismiss('promo-${p.id}', ttl: const Duration(days: 1))),
    );
  }
}
