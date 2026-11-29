import '../data/models/cart_quote.dart';
import '../data/repositories/cart_repository.dart';
import '../features/notifications/notifications_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth/auth_controller.dart';
import '../data/models/product.dart';
import '../data/models/shop.dart';
import '../data/models/promotion.dart';
import '../data/repositories/promotion_repository.dart';
import '../data/repositories/catalog_repository.dart';
import '../data/repositories/content_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/me_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/push_repository.dart';
import '../features/push/push_service.dart';
import 'router.dart';

final productRepositoryProvider =
    Provider((ref) => ProductRepository(ref.read(serverTimeApiProvider)));
final catalogRepositoryProvider =
    Provider((ref) => CatalogRepository(ref.read(serverTimeApiProvider)));
final contentRepositoryProvider =
    Provider((ref) => ContentRepository(ref.read(serverTimeApiProvider)));
final orderRepositoryProvider =
    Provider((ref) => OrderRepository(ref.read(serverTimeApiProvider)));
final zonesProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).zones());

/// Shop profile (lock hours, discount %, orders_enabled, address...). Cached for the session.
final shopProvider = FutureProvider<Shop>((ref) async {
  return ref.read(catalogRepositoryProvider).shop();
});

final brandsProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).brands());
final categoriesProvider =
    FutureProvider((ref) => ref.read(catalogRepositoryProvider).categories());

final ordersListProvider = FutureProvider.autoDispose(
    (ref) => ref.read(orderRepositoryProvider).list());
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
final unreadCountProvider = FutureProvider.autoDispose(
    (ref) => ref.read(notificationRepositoryProvider).unreadCount());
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
final faqProvider = FutureProvider.autoDispose(
    (ref) => ref.read(contentRepositoryProvider).faq());
final pageProvider = FutureProvider.autoDispose.family(
    (ref, String slug) => ref.read(contentRepositoryProvider).page(slug));

final pushRepositoryProvider =
    Provider((ref) => PushRepository(ref.read(serverTimeApiProvider)));

final pushServiceProvider = Provider((ref) => PushService(
      ref.read(pushRepositoryProvider),
      onOpen: (data) {
        final url = data['url']?.toString();
        final order =
            data['orderNumber']?.toString() ?? data['order_number']?.toString();
        if (url != null && url.startsWith('/')) {
          appRouter.go(url);
        } else if (order != null && order.isNotEmpty) {
          appRouter.go('/orders/$order');
        }
      },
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
    final repo = ref.read(productRepositoryProvider);
    final types = ['laptop', 'phone', 'accessory'];
    final pages = await Future.wait(
        [for (final t in types) repo.list(ProductQuery(type: t, perPage: 1))]);
    return {
      for (var i = 0; i < types.length; i++) types[i]: pages[i].meta.total
    };
  } catch (_) {
    return const {};
  }
});
