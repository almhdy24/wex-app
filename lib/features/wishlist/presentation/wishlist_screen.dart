import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/strings.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/cart_action.dart';
import '../../../ui/icons.dart';
import '../../../ui/product_card.dart';
import '../../../ui/skeleton.dart';
import '../../../ui/states.dart';
import 'wishlist_controller.dart';

class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wishlistProvider);
    final signedIn =
        ref.watch(authControllerProvider.select((s) => s.isAuthenticated));
    Widget body;
    if (state.loading && state.items.isEmpty) {
      body = const SkeletonScope(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: SkeletonBox(height: 180, radius: Radii.card)));
    } else if (state.error != null && state.items.isEmpty) {
      body = ErrorState(
          message: Ar.wishlistLoadError,
          error: state.error,
          onRetry: () => ref.read(wishlistProvider.notifier).load());
    } else if (state.items.isEmpty) {
      body = EmptyState(
        icon: LucideIcons.heart,
        title: Ar.wishlistEmptyTitle,
        body: Ar.wishlistEmptyBody,
        actionLabel: Ar.browseStore,
        onAction: () => context.go('/catalog'),
        extra: signedIn
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(Ar.wishlistGuestNote,
                    textAlign: TextAlign.center, style: context.wex.bodyS)),
      );
    } else {
      body = RefreshIndicator(
        color: context.wex.primary,
        onRefresh: () => ref.read(wishlistProvider.notifier).load(),
        child: ListView(
          padding: AppScaffold.listPadding(context, top: 12),
          children: [
            if (!signedIn) ...[
              _GuestNote(onLogin: () => context.push('/login')),
              const SizedBox(height: 12),
            ],
            ...productRows(
              state.items,
              (p) => ProductCard(
                  product: p, onTap: () => context.push('/products/${p.slug}')),
            ),
          ],
        ),
      );
    }
    return AppScaffold(
      appBar: const AppTopBar(title: Ar.wishlist, actions: [CartAction()]),
      body: body,
    );
  }
}

class _GuestNote extends StatelessWidget {
  final VoidCallback onLogin;
  const _GuestNote({required this.onLogin});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.wex.primarySoft,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Row(children: [
          Expanded(
              child: Text(Ar.wishlistGuestNote,
                  style: context.wex.bodyS
                      .copyWith(color: context.wex.onPrimarySoft))),
          const SizedBox(width: 8),
          SecondaryButton(Ar.signIn,
              compact: true, expand: false, onPressed: onLogin),
        ]),
      );
}
