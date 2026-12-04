import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/typography.dart';
import '../../core/network/net_monitor.dart';
import '../../core/network/stale_data.dart';
import '../../core/strings.dart';
import '../../l10n/tr.dart';
import '../../ui/icons.dart';
import '../checkout/presentation/checkout_controller.dart'
    show whatsAppOpenerProvider;

/// "View saved data" was tapped for this issue: the line steps aside until the issue changes.
final netLineDismissedProvider = StateProvider<NetIssue?>((ref) => null);

const _messageKey = {
  NetIssue.slowNetwork: 'net.slow_network',
  NetIssue.slowServer: 'net.slow_server',
  NetIssue.noInternet: 'net.no_internet',
  NetIssue.deviceOffline: 'net.device_offline',
  NetIssue.serverDown: 'net.server_down',
  NetIssue.hostUnreachable: 'net.host_unreachable',
};

/// The ONE network line: quiet and neutral (no banner, no modal, no red), a retry action on every
/// problem, the age of saved data when offline, and the WhatsApp and "view saved" extras when our
/// server is down. Takes no height when there is nothing to say.
class NetLine extends ConsumerWidget {
  /// Test seam for the clock (age of saved data).
  final DateTime Function() now;
  const NetLine({super.key, this.now = DateTime.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final net = ref.watch(connectivityProvider);
    final dismissed = ref.watch(netLineDismissedProvider);
    ref.listen(connectivityProvider, (_, n) {
      if (n.issue != ref.read(netLineDismissedProvider)) {
        ref.read(netLineDismissedProvider.notifier).state = null;
      }
    });
    final issue = net.issue;
    if (issue == null && !net.backOnline) return const SizedBox.shrink();
    if (issue != null && issue == dismissed) return const SizedBox.shrink();
    final p = context.wex;
    final text =
        issue == null ? tr('net.back_online') : tr(_messageKey[issue]!);
    final since = ref.watch(staleSinceProvider);
    final showAge = since != null &&
        (issue == NetIssue.noInternet ||
            issue == NetIssue.deviceOffline ||
            issue == NetIssue.serverDown ||
            issue == NetIssue.hostUnreachable);
    final shopSide =
        issue == NetIssue.serverDown || issue == NetIssue.hostUnreachable;
    final whatsapp = shopSide ? _whatsappNumber(ref) : '';
    final retry = issue == null
        ? null
        : TextButton(
            key: const Key('net-retry'),
            style: TextButton.styleFrom(
                minimumSize: const Size(48, 44), foregroundColor: p.primary),
            onPressed: () =>
                unawaited(ref.read(connectivityProvider.notifier).retry()),
            child: Text(tr('net.retry')),
          );
    // A status line must not eat the screen: its text scales up to 1.3x only.
    return MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3)),
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Material(
            key: const Key('net-line'),
            color: p.surface2,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.line))),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(_icon(issue), size: 18, color: p.muted),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(text,
                                  key: const Key('net-line-text'),
                                  style:
                                      WexText.bodyS.copyWith(color: p.text))),
                          if (retry != null) retry,
                        ]),
                    if (showAge)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, right: 26),
                        child: Container(
                          key: const Key('net-age'),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: p.bg,
                              border: Border.all(color: p.line),
                              borderRadius: BorderRadius.circular(999)),
                          child: Text(Ar.lastUpdated(now().difference(since)),
                              style: WexText.caption.copyWith(color: p.muted)),
                        ),
                      ),
                    if (shopSide)
                      Wrap(spacing: 8, children: [
                        if (whatsapp.isNotEmpty)
                          TextButton.icon(
                            key: const Key('net-whatsapp'),
                            style: TextButton.styleFrom(
                                minimumSize: const Size(48, 44),
                                foregroundColor: p.primary),
                            icon:
                                const Icon(LucideIcons.messageCircle, size: 18),
                            label: Text(tr('net.whatsapp')),
                            onPressed: () => unawaited(
                                ref.read(whatsAppOpenerProvider)(whatsapp)),
                          ),
                        TextButton(
                          key: const Key('net-view-saved'),
                          style: TextButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              foregroundColor: p.primary),
                          onPressed: () => ref
                              .read(netLineDismissedProvider.notifier)
                              .state = issue,
                          child: Text(tr('net.viewSaved')),
                        ),
                      ]),
                  ]),
            ),
          ),
        ));
  }

  static IconData _icon(NetIssue? i) => switch (i) {
        null => LucideIcons.wifi,
        NetIssue.slowNetwork => LucideIcons.wifiLow,
        NetIssue.slowServer ||
        NetIssue.serverDown ||
        NetIssue.hostUnreachable =>
          LucideIcons.serverCrash,
        NetIssue.noInternet || NetIssue.deviceOffline => LucideIcons.wifiOff,
      };

  /// The shop's number from the saved shop settings (the app-config value when those are not
  /// there yet).
  static String _whatsappNumber(WidgetRef ref) {
    final shop = ref.watch(shopProvider).valueOrNull?.whatsapp.trim() ?? '';
    if (shop.isNotEmpty) return shop;
    return ref.watch(appConfigProvider).config.whatsappNumber.trim();
  }
}

/// Wraps the whole app: the line sits at the very top, above the current screen's header. While
/// it shows it takes the status-bar inset, so the screen below does not pad for it twice.
class NetLineHost extends ConsumerWidget {
  final Widget child;
  final DateTime Function() now;
  const NetLineHost({super.key, required this.child, this.now = DateTime.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final net = ref.watch(connectivityProvider);
    final dismissed = ref.watch(netLineDismissedProvider);
    final visible = (net.issue != null && net.issue != dismissed) ||
        (net.issue == null && net.backOnline);
    return Column(children: [
      if (visible)
        SafeArea(bottom: false, child: NetLine(now: now))
      else
        const SizedBox.shrink(),
      Expanded(
        child: visible
            ? MediaQuery.removePadding(
                context: context, removeTop: true, child: child)
            : child,
      ),
    ]);
  }
}
