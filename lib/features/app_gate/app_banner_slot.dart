import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/network/net_diagnostics.dart';
import '../../core/strings.dart';
import '../../core/utils/launchers.dart';
import '../../ui/app_banner.dart';
import '../../ui/icons.dart';
import 'banner_dismissals.dart';

/// What the slot shows. [id] keys the persisted dismissal; null id = not dismissible.
class BannerSpec {
  final String? id;
  final BannerTone tone;
  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration ttl;
  const BannerSpec({
    this.id,
    required this.tone,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.ttl = const Duration(days: 3),
  });
}

/// One banner at a time, by priority: offline first, then the update notice.
/// Dismissed (and not yet expired) candidates are skipped; empty ones never qualify.
BannerSpec? pickBanner({
  required List<BannerSpec> candidates,
  required bool Function(String id) isDismissed,
}) {
  for (final c in candidates) {
    if (!AppBanner.hasText(c.title) && !AppBanner.hasText(c.body)) continue;
    if (c.id != null && isDismissed(c.id!)) continue;
    return c;
  }
  return null;
}

/// The banner slot of the tab shell: a plain layout child directly above the bottom nav
/// (no overlay, no Positioned). Renders nothing, and takes no height, when no banner applies.
/// Closed-testing switch (`--dart-define=SHOW_AUTH_DEBUG=true`); off in production. Test seam.
final showNetDebugProvider = Provider<bool>((ref) => Env.showAuthDebug);

class AppBannerSlot extends ConsumerWidget {
  const AppBannerSlot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banner = _banner(context, ref);
    if (!ref.watch(showNetDebugProvider)) return banner;
    final diag = ref.watch(netDiagnosticsProvider);
    if (diag == null) return banner;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      banner,
      Container(
        width: double.infinity,
        color: context.wex.surface,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(diag.line,
              key: const Key('net-debug-line'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.wex.label),
        ),
      ),
    ]);
  }

  Widget _banner(BuildContext context, WidgetRef ref) {
    final net = ref.watch(connectivityProvider);
    final cfg = ref.watch(appConfigProvider);
    final dismissals = ref.watch(bannerDismissalsProvider.notifier);
    ref.watch(bannerDismissalsProvider); // rebuild when a dismissal is added

    final spec = pickBanner(
      isDismissed: dismissals.isDismissed,
      candidates: [
        if (net.status == NetStatus.offline ||
            net.status == NetStatus.limited ||
            net.status == NetStatus.serverBusy ||
            net.slow)
          // Priority: offline > limited > serverBusy > slow.
          BannerSpec(
            tone: net.status == NetStatus.offline ||
                    net.status == NetStatus.limited
                ? BannerTone.warning
                : BannerTone.info,
            icon: switch (net.status) {
              NetStatus.offline || NetStatus.limited => LucideIcons.wifiOff,
              NetStatus.serverBusy => LucideIcons.serverCrash,
              _ => LucideIcons.wifiLow,
            },
            title: switch (net.status) {
              NetStatus.offline => Ar.netOffline,
              NetStatus.limited => Ar.netLimited,
              NetStatus.serverBusy => Ar.netServerBusy,
              _ => Ar.netSlow,
            },
            actionLabel: Ar.offlineRetry,
            onAction: () =>
                unawaited(ref.read(connectivityProvider.notifier).check()),
          ),
        if (cfg.flexibleUpdate)
          BannerSpec(
            id: 'update-${cfg.config.latestVersion}',
            tone: BannerTone.info,
            icon: LucideIcons.download,
            title: Ar.updateAvailable,
            actionLabel: Ar.updateAction,
            onAction: () => unawaited(openUrl(cfg.updateUrl)),
          ),
      ],
    );
    if (spec == null) return const SizedBox.shrink();
    return AppBanner(
      tone: spec.tone,
      icon: spec.icon,
      title: spec.title,
      body: spec.body,
      actionLabel: spec.actionLabel,
      onAction: spec.onAction,
      onClose: spec.id == null
          ? null
          : () => unawaited(ref
              .read(bannerDismissalsProvider.notifier)
              .dismiss(spec.id!, ttl: spec.ttl)),
    );
  }
}
