import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../notifications/go_router_nav.dart';
import '../domain/update_policy.dart';
import 'update_controller.dart';
import 'update_sheet.dart';

/// Zero-size host in the tab shell: shows the update sheet when the policy says a prompt is due
/// AND the home screen is the top screen. Over checkout, an order page (payment proof upload),
/// login or any other pushed screen it waits, and shows when the user is back home.
class UpdatePromptHost extends ConsumerStatefulWidget {
  const UpdatePromptHost({super.key});
  @override
  ConsumerState<UpdatePromptHost> createState() => _State();
}

class _State extends ConsumerState<UpdatePromptHost> {
  VoidCallback? _unlisten;
  GoRouter? _router;
  bool _showing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = GoRouter.maybeOf(context);
    if (!identical(r, _router)) {
      _unlisten?.call();
      _router = r;
      _unlisten = r == null
          ? null
          : GoRouterNotificationNav(r).addLocationListener(_schedule);
    }
    _schedule();
  }

  @override
  void dispose() {
    _unlisten?.call();
    super.dispose();
  }

  String get _location =>
      _router == null ? '/' : GoRouterNotificationNav(_router!).location;

  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_maybeShow());
      });

  Future<void> _maybeShow() async {
    if (_showing) return;
    final kind = ref.read(updateControllerProvider).decision.kind;
    if (kind != UpdateKind.optional && kind != UpdateKind.strong) return;
    if (!updatePromptAllowedAt(_location)) return;
    _showing = true;
    try {
      final d =
          await ref.read(updateControllerProvider.notifier).markPrompted();
      if (!mounted) return;
      await showUpdateSheet(context, ref, d);
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(updateControllerProvider.select((s) => s.decision.kind),
        (_, __) => _schedule());
    return const SizedBox.shrink();
  }
}
