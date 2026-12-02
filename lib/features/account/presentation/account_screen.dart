import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/env.dart';
import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../core/utils/launchers.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/scroll_divider_bar.dart';
import '../../policies/data/policy_repository.dart' show activePagesProvider;
import 'account_widgets.dart';
import 'data_saver_tile.dart';
import 'developer_credit.dart';
import 'theme_segmented.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _scroll = ScrollController();
  final _scrolled = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(
        () => _scrolled.value = _scroll.hasClients && _scroll.offset > 0.5);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final shop = ref.watch(shopProvider).valueOrNull;
    final config = ref.watch(appConfigProvider.select((s) => s.config));
    final activePages = ref.watch(activePagesProvider).valueOrNull;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final chevron = rtl ? LucideIcons.chevronLeft : LucideIcons.chevronRight;

    return AppScaffold(
      appBar: ScrollDividerBar(
          title: 'حسابي', showBack: false, scrolled: _scrolled),
      body: ListView(
        controller: _scroll,
        padding: AppScaffold.listPadding(context, top: 8),
        children: [
          if (auth.user?.deletionScheduledAt != null) ...[
            const PendingDeletionBanner(),
            const SizedBox(height: 16),
          ],
          if (auth.isAuthenticated)
            Row(children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: context.wex.text, shape: BoxShape.circle),
                child: Text(
                  auth.user!.name.isNotEmpty
                      ? auth.user!.name.characters.first
                      : 'و',
                  style: WexText.titleL.copyWith(color: context.wex.bg),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(auth.user!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WexText.titleM),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(auth.user!.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.wex.bodyS),
                        ),
                      ),
                    ]),
              ),
            ])
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.wex.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: context.wex.line),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('لم تسجّل الدخول', style: WexText.titleM),
                    const SizedBox(height: 4),
                    Text('سجّل الدخول لمتابعة طلباتك وحفظ بياناتك.',
                        style: context.wex.bodyS),
                    const SizedBox(height: 16),
                    PrimaryButton('تسجيل الدخول',
                        onPressed: () => context.push('/login')),
                  ]),
            ),
          const SizedBox(height: 24),
          const _GroupTitle('نشاطي'),
          _Group(chevron: chevron, items: [
            (LucideIcons.package, 'طلباتي', () => context.go('/orders')),
            if (ref.watch(
                appConfigProvider.select((s) => s.config.flag('wishlist'))))
              (LucideIcons.heart, Ar.wishlist, () => context.push('/wishlist')),
            if (auth.isAuthenticated) ...[
              (
                LucideIcons.bell,
                'الإشعارات',
                () => context.push('/notifications')
              ),
              (
                LucideIcons.bellRing,
                'إعدادات الإشعارات',
                () => context.push('/push-preferences')
              ),
            ],
          ]),
          const SizedBox(height: 24),
          const _GroupTitle(Ar.appearance),
          const ThemeSegmented(),
          const DataSaverTile(),
          const SizedBox(height: 24),
          const _GroupTitle('الدعم والسياسات'),
          _Group(chevron: chevron, items: [
            if (shop?.whatsapp.isNotEmpty ?? false)
              (
                LucideIcons.messageCircle,
                'تواصل معنا عبر واتساب',
                () => openWhatsApp(shop!.whatsapp)
              ),
            for (final p in policies)
              if (activePages == null || activePages.contains(p.$3))
                (
                  p.$1,
                  p.$2,
                  () =>
                      openPolicyRoute(context, ref, policyRouteOf(config, p.$3))
                ),
          ]),
          if (auth.isAuthenticated) ...[
            const SizedBox(height: 24),
            const _GroupTitle(Ar.accountDataHeading),
            _Group(chevron: chevron, items: [
              (
                LucideIcons.download,
                Ar.exportData,
                () => unawaited(exportMyData(context, ref))
              ),
              (
                LucideIcons.userX,
                Ar.deleteAccount,
                () => context.push('/account/delete')
              ),
            ]),
            const SizedBox(height: 24),
            _Group(chevron: null, danger: true, items: [
              (
                LucideIcons.logOut,
                'تسجيل الخروج',
                () => unawaited(confirmLogout(context, ref))
              ),
            ]),
          ],
          const SizedBox(height: 24),
          Center(
              child: Text('ويكس تكنولوجي · الإصدار ${Env.appVersion}',
                  style: context.wex.label)),
          const SizedBox(height: 24),
          const DeveloperCredit(),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w600,
                color: context.wex.muted)),
      );
}

class _Group extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> items;
  final IconData? chevron;
  final bool danger;
  const _Group(
      {required this.items, required this.chevron, this.danger = false});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: context.wex.surface,
          child: Column(children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(indent: 64),
              InkWell(
                onTap: items[i].$3,
                child: SizedBox(
                  height: 64,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    Container(
                      key: const ValueKey('row-icon'),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                          color: context.wex.surface2, shape: BoxShape.circle),
                      child: Icon(items[i].$1,
                          size: 20,
                          color:
                              danger ? context.wex.danger : context.wex.text),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(items[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WexText.body.copyWith(
                              color: danger
                                  ? context.wex.danger
                                  : context.wex.text)),
                    ),
                    if (chevron != null)
                      Icon(chevron, size: 20, color: context.wex.disabled),
                    const SizedBox(width: 12),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      );
}

/// Asks before signing out. Confirming calls the logout, which also sends this device's push
/// token so the server stops notifying it.
Future<void> confirmLogout(BuildContext context, WidgetRef ref) async {
  final yes = await showAppSheet<bool>(
    context,
    title: 'تسجيل الخروج؟',
    builder: (ctx) => Padding(
      key: const ValueKey('logout-sheet'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('ستُنهى جلستك على هذا الجهاز، ولن تصلك إشعارات الحساب عليه.',
            style: WexText.body),
        const SizedBox(height: 16),
        PrimaryButton('تسجيل الخروج',
            key: const ValueKey('logout-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true)),
        const SizedBox(height: 8),
        SecondaryButton('إلغاء',
            key: const ValueKey('logout-cancel'),
            onPressed: () => Navigator.of(ctx).pop(false)),
      ]),
    ),
  );
  if (yes == true) await ref.read(authControllerProvider.notifier).logout();
}
