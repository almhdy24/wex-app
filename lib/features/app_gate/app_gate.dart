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

/// Wraps the whole app: launch gate (force update / maintenance), the flexible-update banner
/// and the persistent offline banner. The banners sit above the routes and take over the
/// status-bar inset while visible, so screens never double-pad.
class AppGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppGate({super.key, required this.child});
  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> with WidgetsBindingObserver {
  bool _updateDismissed = false;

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
    final online = ref.watch(reachabilityProvider);
    final showUpdate = cfg.flexibleUpdate && !_updateDismissed;
    final bannerCount = (online ? 0 : 1) + (showUpdate ? 1 : 0);

    // Fixed slots: the route tree keeps its position (and state) whether banners show or not.
    final body = Column(children: [
      online
          ? const SizedBox.shrink()
          : _TopBanner(
              tone: _Tone.warning,
              icon: LucideIcons.wifiOff,
              text: Ar.offlineBanner,
              actionLabel: Ar.offlineRetry,
              onAction: () =>
                  unawaited(ref.read(reachabilityProvider.notifier).recheck()),
              padTop: true,
            ),
      showUpdate
          ? _TopBanner(
              tone: _Tone.info,
              icon: LucideIcons.download,
              text: Ar.updateAvailable,
              actionLabel: Ar.updateAction,
              onAction: () => unawaited(openUrl(cfg.updateUrl)),
              onClose: () => setState(() => _updateDismissed = true),
              padTop: online,
            )
          : const SizedBox.shrink(),
      Expanded(
        child: MediaQuery.removePadding(
            context: context, removeTop: bannerCount > 0, child: widget.child),
      ),
    ]);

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

enum _Tone { warning, info }

class _TopBanner extends StatelessWidget {
  final _Tone tone;
  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onClose;
  final bool padTop;
  const _TopBanner({
    required this.tone,
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
    required this.padTop,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    final bg = tone == _Tone.warning ? p.accentSoft : p.primarySoft;
    final fg = tone == _Tone.warning ? p.accentInk : p.onPrimarySoft;
    final top = padTop ? MediaQuery.paddingOf(context).top : 0.0;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: bg,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, top + 6, 8, 6),
          child: Row(children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 8),
            Expanded(
                child: Text(text,
                    style: context.wex.bodyS
                        .copyWith(color: fg, fontWeight: FontWeight.w600))),
            TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: fg, minimumSize: const Size(48, 44)),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
            if (onClose != null)
              IconButton(
                tooltip: Ar.close,
                onPressed: onClose,
                icon: Icon(LucideIcons.x, size: 18, color: fg),
              ),
          ]),
        ),
      ),
    );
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
