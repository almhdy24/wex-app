import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../../core/design/palette.dart';
import '../../core/network/net_diagnostics.dart';
import '../../core/strings.dart';
import '../../ui/app_banner.dart';
import '../../ui/app_toast.dart';
import '../../ui/icons.dart';
import '../app_update/presentation/update_controller.dart';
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
  final bool showProgress;
  final double? progress;
  const BannerSpec({
    this.id,
    required this.tone,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.ttl = const Duration(days: 3),
    this.showProgress = false,
    this.progress,
  });
}

/// One banner at a time: the update notice. (Network problems have their own line, see net_line.dart.)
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
    final trace = ref.watch(connectTraceProvider);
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
      if (trace != null)
        Container(
          width: double.infinity,
          color: context.wex.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(trace,
                key: const Key('net-connect-line'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.wex.label),
          ),
        ),
    ]);
  }

  /// Flexible-update download: a slim progress line, then the restart prompt. Neither can be
  /// dismissed (a downloaded update keeps reminding on every app start).
  List<BannerSpec> _updateCandidates(BuildContext context, WidgetRef ref) {
    final u = ref.watch(updateControllerProvider);
    switch (u.phase) {
      case UpdatePhase.idle:
        return const [];
      case UpdatePhase.downloading:
        final p = u.percent;
        return [
          BannerSpec(
            tone: BannerTone.info,
            icon: LucideIcons.download,
            title:
                p == null ? Ar.updateDownloading : Ar.updateDownloadingPct(p),
            progress: p == null ? null : p / 100,
            showProgress: true,
          ),
        ];
      case UpdatePhase.downloaded:
        return [
          BannerSpec(
            tone: BannerTone.success,
            icon: LucideIcons.circleCheck,
            title: Ar.updateDownloaded,
            actionLabel: Ar.updateRestart,
            onAction: () => unawaited(() async {
              final ok =
                  await ref.read(updateControllerProvider.notifier).restart();
              if (!ok && context.mounted) {
                AppToast.error(context, Ar.updateFailed);
              }
            }()),
          ),
        ];
    }
  }

  Widget _banner(BuildContext context, WidgetRef ref) {
    final dismissals = ref.watch(bannerDismissalsProvider.notifier);
    ref.watch(bannerDismissalsProvider); // rebuild when a dismissal is added

    final spec = pickBanner(
      isDismissed: dismissals.isDismissed,
      candidates: [
        ..._updateCandidates(context, ref),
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
      showProgress: spec.showProgress,
      progress: spec.progress,
      onClose: spec.id == null
          ? null
          : () => unawaited(ref
              .read(bannerDismissalsProvider.notifier)
              .dismiss(spec.id!, ttl: spec.ttl)),
    );
  }
}
