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
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import 'account_widgets.dart';
import 'developer_credit.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final shop = ref.watch(shopProvider).valueOrNull;
    final config = ref.watch(appConfigProvider.select((s) => s.config));
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final chevron = rtl ? LucideIcons.chevronLeft : LucideIcons.chevronRight;

    return AppScaffold(
      appBar: const AppTopBar(title: 'حسابي', showBack: false),
      body: ListView(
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
          const _ThemeModePicker(),
          const SizedBox(height: 24),
          const _GroupTitle('الدعم والسياسات'),
          _Group(chevron: chevron, items: [
            if (shop?.whatsapp.isNotEmpty ?? false)
              (
                LucideIcons.messageCircle,
                'تواصل معنا عبر واتساب',
                () => openWhatsApp(shop!.whatsapp)
              ),
            (
              LucideIcons.circleHelp,
              'الأسئلة الشائعة',
              () => context.push('/faq')
            ),
            for (final p in policies)
              (p.$1, p.$2, () => openPolicy(config.policyUrl(p.$3))),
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
                () => ref.read(authControllerProvider.notifier).logout()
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
        child: Text(text, style: context.wex.label),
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
              if (i > 0) const Divider(indent: 68),
              InkWell(
                onTap: items[i].$3,
                child: SizedBox(
                  height: 56,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    Container(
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

/// System / light / dark, persisted locally.
class _ThemeModePicker extends ConsumerWidget {
  const _ThemeModePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    const options = [
      (ThemeMode.system, Ar.themeSystem),
      (ThemeMode.light, Ar.themeLight),
      (ThemeMode.dark, Ar.themeDark),
    ];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (m, label) in options)
        ChoiceChip(
          label: Text(label),
          selected: mode == m,
          labelStyle: WexText.body.copyWith(
              color: mode == m ? context.wex.onInverse : context.wex.text,
              fontWeight: FontWeight.w500),
          onSelected: (_) => ref.read(themeModeProvider.notifier).set(m),
        ),
    ]);
  }
}
