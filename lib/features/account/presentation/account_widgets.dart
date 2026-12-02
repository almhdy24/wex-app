import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/env.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/app_config.dart';
import '../../../core/strings.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../policies/domain/policy_document.dart';
import '../../product/presentation/product_providers.dart'
    show shareServiceProvider;
import 'account_controllers.dart';
import 'developer_credit.dart' show externalLinkOpenerProvider;

/// Pages shown in the Support list: icon, label, page slug. A row is hidden when `/pages/overrides`
/// says its page is not published (see [activePagesProvider]).
const policies = <(IconData, String, String)>[
  (LucideIcons.circleHelp, Ar.faq, 'faq'),
  (LucideIcons.truck, Ar.deliveryPage, 'delivery'),
  (LucideIcons.undo2, Ar.returns, 'returns'),
  (LucideIcons.fileText, Ar.terms, 'terms'),
  (LucideIcons.shieldCheck, Ar.privacy, 'privacy'),
  (LucideIcons.phone, Ar.contactUs, 'contact'),
  (LucideIcons.info, Ar.aboutPage, 'about'),
];

/// A policy URL from /app-config: a path (`/terms`) on the store site or a full https link.
/// Anything else is ignored (never opens a scheme other than https).
String? resolvePolicyUrl(String raw, {String origin = Env.origin}) {
  final u = raw.trim();
  if (u.startsWith('/') && !u.startsWith('//')) return '$origin$u';
  if (u.startsWith('https://')) return u;
  return null;
}

/// Page slug for [kind] (a page slug, or a `policy_urls` key whose link points at one).
String? policySlugOf(AppConfig config, String kind) =>
    policySlugs.contains(kind)
        ? kind
        : policySlugFor(config.policyUrl(kind), origin: Env.origin);

/// Where tapping [kind] goes: `/policy/<slug>` (the in-app reader), or the https link from
/// /app-config when it points at another site; null when there is nowhere to go.
String? policyRouteOf(AppConfig config, String kind) {
  final slug = policySlugOf(config, kind);
  if (slug != null) return '/policy/$slug';
  return resolvePolicyUrl(config.policyUrl(kind));
}

/// Opens [route] from [policyRouteOf]: the reader in the app, other sites in the browser.
void openPolicyRoute(BuildContext context, WidgetRef ref, String? route) {
  if (route == null) return;
  if (route.startsWith('/')) {
    unawaited(context.push(route));
  } else {
    unawaited(ref.read(externalLinkOpenerProvider)(route));
  }
}

/// Shown while the account waits for deletion; one tap cancels it.
class PendingDeletionBanner extends ConsumerStatefulWidget {
  const PendingDeletionBanner({super.key});
  @override
  ConsumerState<PendingDeletionBanner> createState() =>
      _PendingDeletionBannerState();
}

class _PendingDeletionBannerState extends ConsumerState<PendingDeletionBanner> {
  bool _busy = false;

  Future<void> _cancel() async {
    setState(() => _busy = true);
    final f = await cancelPendingDeletion(ref);
    if (!mounted) return;
    setState(() => _busy = false);
    if (f == null) {
      AppToast.success(context, Ar.deletionCancelled);
    } else {
      AppToast.failure(context, f, onRetry: _cancel);
    }
  }

  @override
  Widget build(BuildContext context) {
    final at = ref.watch(
        authControllerProvider.select((s) => s.user?.deletionScheduledAt));
    if (at == null) return const SizedBox.shrink();
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: context.wex.dangerBg,
            borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Ar.deletionPendingBanner(formatDateAr(at)),
              style: WexText.body.copyWith(
                  color: context.wex.dangerText, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          SecondaryButton(Ar.deletionCancel,
              expand: false, onPressed: _busy ? null : _cancel),
        ]),
      ),
    );
  }
}

/// Loads the account export and offers it as JSON text: share sheet or copy.
Future<void> exportMyData(BuildContext context, WidgetRef ref) async {
  AppToast.info(context, Ar.exportLoading);
  final String text;
  try {
    text = await loadExportText(ref);
  } on ApiException catch (e) {
    if (context.mounted) AppToast.failure(context, e.failure);
    return;
  }
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    title: Ar.exportReadyTitle,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(Ar.exportReadyBody, style: WexText.body),
        const SizedBox(height: 16),
        PrimaryButton(Ar.exportShare, icon: LucideIcons.share2,
            onPressed: () async {
          final shared = await ref
              .read(shareServiceProvider)
              .shareText(text, subject: Ar.exportData);
          if (!shared) {
            await Clipboard.setData(ClipboardData(text: text));
            if (ctx.mounted) AppToast.success(ctx, Ar.exportCopied);
          }
        }),
        const SizedBox(height: 8),
        SecondaryButton(Ar.exportCopy, icon: LucideIcons.copy,
            onPressed: () async {
          await Clipboard.setData(ClipboardData(text: text));
          if (ctx.mounted) AppToast.success(ctx, Ar.exportCopied);
        }),
      ]),
    ),
  );
}
