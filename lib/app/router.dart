import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/wex_scaffold_shell.dart';
import '../features/account/presentation/account_screen.dart';
import '../features/account/presentation/delete_account_screen.dart';
import '../features/account/presentation/push_preferences_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/verify_screen.dart';
import '../features/cart/cart_screen.dart';
import '../features/catalog/presentation/catalog_screen.dart';
import '../features/checkout/presentation/checkout_screen.dart';
import '../features/compare/presentation/compare_screen.dart';
import '../features/content/content_page_screen.dart';
import '../features/content/faq_screen.dart';
import '../features/errors/not_found_screen.dart';
import '../features/home/home_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/orders/presentation/order_detail_screen.dart';
import '../features/orders/presentation/orders_screen.dart';
import '../features/policies/presentation/policy_screen.dart';
import '../features/product/presentation/product_detail_screen.dart';
import '../features/wishlist/presentation/wishlist_screen.dart';

/// Root navigator: toasts, sheets and dialogs shown from outside a screen use it.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Shared-axis style push: short fade + slight slide from the inline end (RTL-aware).
/// Respects the OS "remove animations" setting.
CustomTransitionPage<void> _push(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (context, animation, secondary, child) {
        if (MediaQuery.of(context).disableAnimations) return child;
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position:
                Tween<Offset>(begin: const Offset(-0.06, 0), end: Offset.zero)
                    .animate(curved),
            child: child,
          ),
        );
      },
    );

final appRouter = buildAppRouter();

/// The customer router. [routes] and [initialLocation] exist so tests can mount the real
/// redirect and error page over stub screens.
GoRouter buildAppRouter(
        {String initialLocation = '/', List<RouteBase>? routes}) =>
    GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: initialLocation,
      routes: routes ?? _appRoutes(),
      redirect: appRedirect,
      errorBuilder: (context, state) => NotFoundScreen(error: state.error),
    );

/// The customer app has no admin area: any /admin path goes home (never a navigation target,
/// never an error page that names the path).
String? appRedirect(BuildContext context, GoRouterState state) {
  final path = state.uri.path;
  if (path == '/admin' || path.startsWith('/admin/')) return '/';
  return null;
}

List<RouteBase> _appRoutes() => [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => WexScaffoldShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (c, s) => const HomeScreen())
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/catalog',
              builder: (c, s) => CatalogScreen(
                initialType: s.uri.queryParameters['type'],
                initialSearch: s.uri.queryParameters['search'],
                autofocusSearch: s.uri.queryParameters['focus'] == '1',
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/orders', builder: (c, s) => const OrdersScreen())
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/account', builder: (c, s) => const AccountScreen())
          ]),
        ],
      ),
      GoRoute(
        path: '/products/:slug',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (c, s) =>
            _push(s, ProductDetailScreen(slug: s.pathParameters['slug']!)),
      ),
      // Web-style product link (https://<site>/p/<slug>) opens the same screen.
      GoRoute(
        path: '/p/:slug',
        redirect: (c, s) => '/products/${s.pathParameters['slug']}',
      ),
      GoRoute(
          path: '/cart',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const CartScreen())),
      GoRoute(
          path: '/checkout',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const CheckoutScreen())),
      GoRoute(
        path: '/orders/:number',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (c, s) => _push(
            s,
            OrderDetailScreen(
              orderNumber: s.pathParameters['number']!,
              justCreated:
                  (s.extra is Map && (s.extra as Map)['justCreated'] == true),
            )),
      ),
      GoRoute(
          path: '/compare',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const CompareScreen())),
      GoRoute(
          path: '/wishlist',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const WishlistScreen())),
      GoRoute(
          path: '/notifications',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const NotificationsScreen())),
      GoRoute(
          path: '/account/delete',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const DeleteAccountScreen())),
      GoRoute(
          path: '/push-preferences',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const PushPreferencesScreen())),
      GoRoute(
          path: '/policy/:slug',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) =>
              _push(s, PolicyScreen(slug: s.pathParameters['slug'] ?? ''))),
      GoRoute(
          path: '/faq',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const FaqScreen())),
      GoRoute(
        path: '/pages/:slug',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (c, s) =>
            _push(s, ContentPageScreen(slug: s.pathParameters['slug']!)),
      ),
      GoRoute(
          path: '/login',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (c, s) => _push(s, const LoginScreen())),
      GoRoute(
        path: '/verify',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (c, s) =>
            _push(s, VerifyScreen(email: s.uri.queryParameters['email'] ?? '')),
      ),
    ];
