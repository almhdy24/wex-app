import 'dart:async';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth_controller.dart';
import '../core/design/theme_mode_controller.dart';
import '../core/errors/crash_reporter.dart';
import '../core/network/app_config.dart';
import '../core/network/happy_connect.dart' show connectTraceSink;
import '../core/network/net_diagnostics.dart';
import '../core/network/net_monitor.dart';
import '../core/network/net_probe.dart';
import '../core/network/stale_data.dart';
import '../data/models/cart_quote.dart';
import '../data/models/product.dart';
import '../data/models/promotion.dart';
import '../data/models/shop.dart';
import '../data/repositories/cart_repository.dart';
import '../data/repositories/catalog_repository.dart';
import '../data/repositories/me_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/promotion_repository.dart';
import '../data/repositories/push_repository.dart';
import '../features/app_gate/app_config_controller.dart';
import '../features/home/home_screen.dart' show featuredProvider;
import '../features/notifications/go_router_nav.dart';
import '../features/notifications/notification_navigator.dart';
import '../features/notifications/notifications_controller.dart';
import '../features/product/presentation/product_detail_screen.dart'
    show productDetailProvider;
import '../features/push/push_service.dart';
import 'env.dart';
import 'router.dart';

final productRepositoryProvider =
    Provider((ref) => ProductRepository(ref.read(serverTimeApiProvider)));
final catalogRepositoryProvider =
    Provider((ref) => CatalogRepository(ref.read(serverTimeApiProvider)));
final orderRepositoryProvider =
    Provider((ref) => OrderRepository(ref.read(serverTimeApiProvider)));
final zonesProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).zones());

/// Crash reporting sink. No-op by default (no Crashlytics/Sentry is installed).
final crashReporterProvider =
    Provider<CrashReporter>((ref) => const NoopCrashReporter());

/// Test seams: stand-ins for the independent internet probe and the /health probe (null = real).
final independentProbeProvider = Provider<IndependentProbe?>((ref) => null);
final healthProbeProvider = Provider<HealthProbe?>((ref) => null);
final interfacePresenceProvider = Provider<InterfacePresence?>((ref) => null);

/// The network line: which problem (if any) to tell the user about. Judged only by independent
/// probes and GET /health; API calls just report how long they run and when they fail.
final connectivityProvider = StateNotifierProvider<NetMonitor, NetState>((ref) {
  final diag = ref.read(netDiagnosticsProvider.notifier);
  final n = NetMonitor(
    ref.read(independentProbeProvider) ?? independentProbe(),
    ref.read(healthProbeProvider) ?? healthProbe(),
    interface: ref.read(interfacePresenceProvider),
    config: ref.read(appConfigProvider).config.net,
  );
  // Thresholds come from /app-config; bundled defaults until it loads.
  ref.listen(appConfigProvider.select((s) => s.config.net),
      (_, net) => n.updateConfig(net));
  final api = ref.read(serverTimeApiProvider);
  api.onNetEvent = diag.record;
  api.onLoadStart = n.loadStarted;
  api.onLoadEnd = n.loadFinished;
  api.onRequestFailed = n.requestFailed;
  final stale = ref.read(staleSinceProvider.notifier);
  api.onStaleServed = stale.served;
  api.onFreshData = stale.fresh;
  Timer? pending;
  // Background revalidation replaced cached catalogue data: screens re-read the cache.
  api.onRevalidated = () {
    pending ??= Timer(const Duration(milliseconds: 250), () {
      pending = null;
      ref.invalidate(shopProvider);
      ref.invalidate(featuredProvider);
      ref.invalidate(dealsProvider);
      ref.invalidate(categoryCountsProvider);
      ref.invalidate(categoriesProvider);
      ref.invalidate(brandsProvider);
      ref.invalidate(promotionsProvider);
      ref.invalidate(productDetailProvider);
    });
  };
  ref.onDispose(() => pending?.cancel());
  if (Env.showAuthDebug) {
    var alive = true;
    ref.onDispose(() {
      alive = false;
      connectTraceSink = null;
    });
    connectTraceSink = (t) async {
      final kind = await defaultNetworkKind();
      if (alive) {
        ref.read(connectTraceProvider.notifier).state =
            '${kind.name} | ${t.line}';
      }
    };
  }
  n.start();
  return n;
});

/// True unless a problem line says the API is out of reach. Used where only a yes/no is needed
/// (e.g. retrying the session restore on recovery).
final reachabilityProvider = Provider<bool>(
    (ref) => !ref.watch(connectivityProvider.select((s) => switch (s.issue) {
          NetIssue.noInternet ||
          NetIssue.deviceOffline ||
          NetIssue.serverDown ||
          NetIssue.hostUnreachable =>
            true,
          _ => false,
        })));

final appConfigRepositoryProvider = Provider((ref) => AppConfigRepository());

/// /app-config: version gate, maintenance, flags, WhatsApp number, price-lock hours, hours.
final appConfigProvider =
    StateNotifierProvider<AppConfigController, AppConfigState>(
        (ref) => AppConfigController(ref.read(appConfigRepositoryProvider)));

final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
    (ref) => ThemeModeController());

/// Shop profile (lock hours, discount %, orders_enabled, address...). The values owned by
/// /app-config (WhatsApp number, price-lock hours, opening hours) override the shop's.
final shopProvider = FutureProvider<Shop>((ref) async {
  final cfg = ref.watch(appConfigProvider.select((s) => s.config));
  final shop = await ref.read(catalogRepositoryProvider).shop();
  if (!cfg.loaded) return shop;
  return shop.withConfig(
    whatsapp: cfg.whatsappNumber,
    lockHours: cfg.priceLockHours,
    storeHours: cfg.storeHours,
  );
});

final brandsProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).brands());
final categoriesProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).categories());

final ordersListProvider = FutureProvider.autoDispose((ref) {
  // Re-fetch when the signed-in user changes (e.g. after the re-login sheet).
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  // Guests have no orders and never call the authenticated endpoint.
  if (uid == null) return Future.value(const OrderPage([]));
  return ref.read(orderRepositoryProvider).page();
});
final orderDetailProvider = FutureProvider.autoDispose.family(
    (ref, String number) => ref.read(orderRepositoryProvider).detail(number));

final meRepositoryProvider =
    Provider((ref) => MeRepository(ref.read(serverTimeApiProvider)));
final notificationRepositoryProvider =
    Provider((ref) => NotificationRepository(ref.read(serverTimeApiProvider)));
final notificationsControllerProvider =
    StateNotifierProvider.autoDispose<NotificationsController, NotifState>(
        (ref) => NotificationsController(
            ref.read(notificationRepositoryProvider),
            () => ref.invalidate(unreadCountProvider)));
final centerPrefsProvider = FutureProvider.autoDispose(
    (ref) => ref.read(notificationRepositoryProvider).centerPrefs());
final unreadCountProvider = FutureProvider.autoDispose((ref) {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (uid == null) return Future.value(0); // guests have no notifications
  return ref.read(notificationRepositoryProvider).unreadCount();
});
final cartRepositoryProvider =
    Provider((ref) => CartRepository(ref.read(serverTimeApiProvider)));

/// Server quote for a cart; null on any failure so screens fall back to the local estimate.
final cartQuoteProvider =
    FutureProvider.autoDispose.family<CartQuote?, QuoteArgs>((ref, a) async {
  if (a.items.isEmpty) return null;
  try {
    return await ref.read(cartRepositoryProvider).quote(a);
  } catch (_) {
    return null;
  }
});

final pushRepositoryProvider =
    Provider((ref) => PushRepository(ref.read(serverTimeApiProvider)));

/// Opens the screen a tapped notification points to (see [NotificationRouter]).
final notificationNavigatorProvider = Provider((ref) {
  final n = NotificationNavigator(
    nav: GoRouterNotificationNav(appRouter),
    auth: () {
      final s = ref.read(authControllerProvider);
      return (bootstrapped: s.bootstrapped, signedIn: s.isAuthenticated);
    },
  );
  ref.listen(authControllerProvider, (_, __) => n.onAuthChanged());
  ref.onDispose(n.dispose);
  return n;
});

final pushServiceProvider = Provider((ref) => PushService(
      ref.read(pushRepositoryProvider),
      // Guests never call authenticated endpoints: the token is registered on sign-in.
      isSignedIn: () => ref.read(authControllerProvider).isAuthenticated,
      onOpen: (data) => ref.read(notificationNavigatorProvider).open(data),
      onToken: (t) => ref.read(pushTokenProvider.notifier).state = t,
    ));

/// Real accessories from the store (for "أكمل جهازك" in the cart). Empty → row hidden.
final accessoriesProvider = FutureProvider.autoDispose((ref) async {
  final page = await ref
      .read(productRepositoryProvider)
      .list(const ProductQuery(type: 'accessory', perPage: 8));
  return page.items;
});

final promotionRepositoryProvider =
    Provider((ref) => PromotionRepository(ref.read(serverTimeApiProvider)));

/// Active promotions for a placement. Any failure -> empty list (no hole, no error UI).
final promotionsProvider = FutureProvider.autoDispose
    .family<List<Promotion>, String>((ref, placement) async {
  try {
    return await ref.read(promotionRepositoryProvider).list(placement);
  } catch (_) {
    return const [];
  }
});

/// Products with a compare-at price (deals). Empty on any failure.
final dealsProvider =
    FutureProvider.autoDispose<List<ProductListItem>>((ref) async {
  try {
    final page = await ref
        .read(productRepositoryProvider)
        .list(const ProductQuery(dealsOnly: true, perPage: 8));
    return page.items;
  } catch (_) {
    return const [];
  }
});

/// Item counts per type for the home category cells. Failures -> empty map (counts simply hide).
final categoryCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  try {
    var disposed = false;
    ref.onDispose(() => disposed = true);
    final counts = (await ref.watch(shopProvider.future)).typeCounts;
    if (counts != null) return counts;

    // Older shop snapshots lack counts. Keep the tiles working without a burst.
    if (disposed) return const {};
    final repo = ref.read(productRepositoryProvider);
    final legacy = <String, int>{};
    for (final type in const ['laptop', 'phone', 'accessory']) {
      if (disposed) break;
      final page = await repo.list(ProductQuery(type: type, perPage: 1));
      legacy[type] = page.meta.total;
    }
    return legacy;
  } catch (_) {
    return const {};
  }
});
