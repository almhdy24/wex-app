import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/design/typography.dart';
import '../../core/format/time_ago.dart';
import '../../core/strings.dart';
import '../../data/models/app_notification.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/app_toast.dart';
import '../../ui/app_top_bar.dart';
import '../../ui/icons.dart';
import '../../ui/skeleton.dart';
import '../../ui/states.dart';
import 'notifications_controller.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) {
        ref.read(notificationsControllerProvider.notifier).loadMore();
      }
    });
  }

  bool _pendingUndo = false;

  @override
  void dispose() {
    // Leaving the screen commits a pending delete instead of leaving it dangling.
    if (_pendingUndo) AppToast.dismiss();
    _scroll.dispose();
    super.dispose();
  }

  void _delete(AppNotification n) {
    final c = ref.read(notificationsControllerProvider.notifier);
    final idx = c.removeLocal(n);
    if (idx == null) return;
    _pendingUndo = true;
    AppToast.undo(context, 'تم حذف الإشعار',
        onUndo: () => c.restore(n, idx),
        onClosed: (reason) {
          _pendingUndo = false;
          if (reason != ToastClose.action) unawaited(c.commitDelete(n));
        });
  }

  @override
  Widget build(BuildContext context) {
    // Guests can browse the whole store; sign-in is only asked for here, at checkout and for wishlist.
    if (!ref.watch(authControllerProvider).isAuthenticated) {
      return AppScaffold(
        appBar: const AppTopBar(title: 'الإشعارات'),
        body: EmptyState(
          icon: LucideIcons.bell,
          title: Ar.loginNeededNotifications,
          actionLabel: Ar.signIn,
          onAction: () => context.push('/login'),
        ),
      );
    }
    final st = ref.watch(notificationsControllerProvider);
    final ctl = ref.read(notificationsControllerProvider.notifier);
    final hasUnread = st.items.any((n) => !n.isRead);
    return AppScaffold(
      appBar: AppTopBar(title: 'الإشعارات', actions: [
        if (hasUnread)
          IconButton(
              tooltip: 'علّم الكل كمقروء',
              onPressed: ctl.markAll,
              icon: const Icon(LucideIcons.checkCheck, size: 22)),
        IconButton(
            tooltip: 'إعدادات الإشعارات',
            onPressed: () => context.push('/push-preferences'),
            icon: const Icon(LucideIcons.settings, size: 22)),
      ]),
      body: Column(children: [
        _Filters(value: st.filter, onChanged: ctl.setFilter),
        Expanded(child: _body(st, ctl)),
      ]),
    );
  }

  Widget _body(NotifState st, NotificationsController ctl) {
    if (st.loading) {
      return SkeletonScope(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: AppScaffold.listPadding(context, top: 4),
          children: [
            for (var i = 0; i < 5; i++) ...const [
              SkeletonBox(height: 76, radius: Radii.card),
              SizedBox(height: 8)
            ]
          ],
        ),
      );
    }
    if (st.error) return ErrorState(error: st.failure, onRetry: ctl.refresh);
    if (st.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: ctl.refresh,
        child: ListView(children: [
          SizedBox(
            height: 420,
            child: EmptyState(
              icon: LucideIcons.bell,
              title: st.filter == null
                  ? 'لا توجد إشعارات'
                  : 'لا توجد إشعارات في هذا القسم',
              body: 'ستظهر هنا تحديثات طلباتك.',
            ),
          ),
        ]),
      );
    }
    final now = DateTime.now().toUtc();
    final rows = <Object>[]; // String header | AppNotification
    String? last;
    for (final n in st.items) {
      final b = n.createdAt == null ? 'أقدم' : dayBucket(now, n.createdAt!);
      if (b != last) {
        rows.add(b);
        last = b;
      }
      rows.add(n);
    }
    return RefreshIndicator(
      onRefresh: ctl.refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppScaffold.listPadding(context, top: 4),
        itemCount: rows.length + (st.loadingMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i >= rows.length) {
            return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                    child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2))));
          }
          final r = rows[i];
          if (r is String) {
            return Padding(
              padding: const EdgeInsetsDirectional.only(top: 16, bottom: 8),
              child: Text(r,
                  style: WexText.titleM
                      .copyWith(fontSize: 14, color: context.wex.muted)),
            );
          }
          final n = r as AppNotification;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Dismissible(
              key: ValueKey('n${n.id}'),
              background: _SwipeBg(
                  icon: LucideIcons.check,
                  label: 'مقروء',
                  color: context.wex.primary,
                  alignStart: true),
              secondaryBackground: _SwipeBg(
                  icon: LucideIcons.trash2,
                  label: 'حذف',
                  color: context.wex.danger,
                  alignStart: false),
              confirmDismiss: (dir) async {
                if (dir == DismissDirection.startToEnd) {
                  unawaited(ctl.markRead(n));
                  return false;
                }
                return true;
              },
              onDismissed: (_) => _delete(n),
              child: _NotifTile(
                n: n,
                onTap: () {
                  unawaited(ctl.markRead(n));
                  final route = n.route;
                  if (route != null) context.push(route);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const _Filters({required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    const items = <(String?, String)>[
      (null, 'الكل'),
      ('orders', 'الطلبات'),
      ('promos', 'العروض')
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(children: [
        for (final (v, label) in items)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              label: Text(label),
              selected: value == v,
              showCheckmark: false,
              onSelected: (_) => onChanged(v),
              selectedColor: context.wex.primary,
              backgroundColor: context.wex.surface,
              side: BorderSide(color: context.wex.line),
              labelStyle: WexText.bodyS.copyWith(
                  color: value == v ? context.wex.onInverse : context.wex.text,
                  fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.pill)),
            ),
          ),
      ]),
    );
  }
}

class _SwipeBg extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool alignStart;
  const _SwipeBg(
      {required this.icon,
      required this.label,
      required this.color,
      required this.alignStart});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(Radii.card)),
        alignment: alignStart
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: context.wex.onPrimary, size: 20),
          const SizedBox(width: 8),
          Text(label,
              style: WexText.bodyS.copyWith(
                  color: context.wex.onPrimary, fontWeight: FontWeight.w600)),
        ]),
      );
}

IconData _iconFor(String type) => notificationIcon(type);

/// Icon per notification type (orders by default).
IconData notificationIcon(String type) {
  if (type.startsWith('payment')) return LucideIcons.creditCard;
  if (type == 'price_lock_expiring') return LucideIcons.clock;
  if (type == 'back_in_stock') return LucideIcons.packageCheck;
  if (type == 'announcement' || type == 'price_alert') return LucideIcons.tag;
  if (type == 'account_deletion_requested') return LucideIcons.userX;
  if (type == 'account_deletion_cancelled') return LucideIcons.userCheck;
  return LucideIcons.package;
}

class _NotifTile extends StatelessWidget {
  final AppNotification n;
  final VoidCallback onTap;
  const _NotifTile({required this.n, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: n.isRead ? context.wex.surface : context.wex.primarySoft,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card),
            side: BorderSide(color: context.wex.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: context.wex.primarySoft,
                    borderRadius: BorderRadius.circular(Radii.control),
                    border: Border.all(color: context.wex.primaryLine)),
                child: Icon(_iconFor(n.type),
                    size: 20, color: context.wex.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(n.title,
                                style: WexText.body.copyWith(
                                    fontWeight: n.isRead
                                        ? FontWeight.w500
                                        : FontWeight.w700))),
                        if (!n.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsetsDirectional.only(start: 8),
                            decoration: BoxDecoration(
                                color: context.wex.primary,
                                shape: BoxShape.circle),
                          ),
                      ]),
                      if (n.body.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(n.body, style: context.wex.bodyS)),
                      if (n.createdAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              timeAgo(DateTime.now().toUtc(), n.createdAt!),
                              style: WexText.bodyS.copyWith(
                                  color: context.wex.muted, fontSize: 12)),
                        ),
                    ]),
              ),
            ]),
          ),
        ),
      );
}
