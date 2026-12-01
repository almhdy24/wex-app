import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import 'push_permission.dart';

/// Asks for notification permission once, shortly after the home screen is on screen (after the
/// splash, never blocking the first render): our own explanation first, the system dialog only on
/// "enable". An earlier answer (declined, enabled, or already granted) is never asked again.
/// The other entry points (after the first order, the notification settings) stay as they are.
class FirstLaunchPushPrompt extends ConsumerStatefulWidget {
  /// Splash holds at most 2 s plus its 320 ms exit.
  final Duration delay;
  const FirstLaunchPushPrompt(
      {super.key, this.delay = const Duration(milliseconds: 2800)});

  static bool _doneThisSession = false;

  /// Tests: forget the in-memory once-per-launch guard.
  static void resetForTest() => _doneThisSession = false;

  @override
  ConsumerState<FirstLaunchPushPrompt> createState() => _State();
}

class _State extends ConsumerState<FirstLaunchPushPrompt> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    if (FirstLaunchPushPrompt._doneThisSession) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(widget.delay, () => unawaited(_maybeAsk()));
    });
  }

  Future<void> _maybeAsk() async {
    if (!mounted || FirstLaunchPushPrompt._doneThisSession) return;
    FirstLaunchPushPrompt._doneThisSession = true;
    final svc = ref.read(pushServiceProvider);
    if (await svc.alreadyAsked() || await svc.permissionGranted()) return;
    final ctx = rootNavigatorKey.currentContext;
    if (!mounted || ctx == null || !ctx.mounted) return;
    await explainAndRequestPush(ctx, ref);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
