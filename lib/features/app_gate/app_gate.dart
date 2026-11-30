import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/typography.dart';
import '../../core/strings.dart';
import '../../core/utils/launchers.dart';
import '../../core/utils/ttl_cache.dart';
import '../../ui/buttons.dart';
import '../../ui/icons.dart';

/// Wraps the whole app: launch gate (force update / maintenance). The flexible-update and
/// offline banners are not here any more: they are AppBanner instances in the tab shell.
class AppGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppGate({super.key, required this.child});
  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> with WidgetsBindingObserver {
  /// Hosting budget: coming back to the app refreshes /app-config at most once a minute.
  final _resumeGate = ResumeThrottle();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _resumeGate.allow()) {
      unawaited(ref.read(appConfigProvider.notifier).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(appConfigProvider);
    // Offline and update banners live in the tab shell (AppBannerSlot, above the bottom nav).
    final body = widget.child;

    return Stack(children: [
      Positioned.fill(child: body),
      if (!cfg.ready) const Positioned.fill(child: _LaunchCover()),
      if (cfg.ready && cfg.forceUpdate)
        Positioned.fill(child: _ForceUpdateScreen(url: cfg.updateUrl)),
      if (cfg.ready && !cfg.forceUpdate && cfg.maintenance)
        Positioned.fill(
          child: _MaintenanceScreen(
            message: cfg.config.maintenanceMessage,
            onRetry: () =>
                unawaited(ref.read(appConfigProvider.notifier).refresh()),
          ),
        ),
    ]);
  }
}

/// Opaque cover until the config is known (at most ~2 s; the splash plays above it).
class _LaunchCover extends StatelessWidget {
  const _LaunchCover();
  @override
  Widget build(BuildContext context) => ColoredBox(color: context.wex.bg);
}

class _BlockingScreen extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;
  const _BlockingScreen({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: context.wex.bg,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 56, color: context.wex.muted),
                  const SizedBox(height: 16),
                  Text(title,
                      textAlign: TextAlign.center, style: WexText.titleL),
                  const SizedBox(height: 8),
                  Text(body,
                      textAlign: TextAlign.center,
                      style: context.wex.bodyS.copyWith(fontSize: 15)),
                  const SizedBox(height: 24),
                  PrimaryButton(actionLabel, onPressed: onAction),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _ForceUpdateScreen extends StatelessWidget {
  final String url;
  const _ForceUpdateScreen({required this.url});
  @override
  Widget build(BuildContext context) => _BlockingScreen(
        icon: LucideIcons.download,
        title: Ar.updateRequiredTitle,
        body: Ar.updateRequiredBody,
        actionLabel: Ar.updateNow,
        onAction: () => unawaited(openUrl(url)),
      );
}

class _MaintenanceScreen extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _MaintenanceScreen({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => _BlockingScreen(
        icon: LucideIcons.wrench,
        title: Ar.maintenanceTitle,
        body: message,
        actionLabel: Ar.maintenanceRetry,
        onAction: onRetry,
      );
}
