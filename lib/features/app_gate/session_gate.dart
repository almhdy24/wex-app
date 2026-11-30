import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/router.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/design/typography.dart';
import '../../core/strings.dart';
import '../../ui/app_sheet.dart';
import '../../ui/buttons.dart';

/// Shows ONE re-login sheet when a signed-in session can no longer be renewed. Logging in
/// pushes /login above whatever the user was doing, so finishing (or cancelling) returns
/// exactly there.
class SessionGate extends ConsumerStatefulWidget {
  final Widget child;
  const SessionGate({super.key, required this.child});
  @override
  ConsumerState<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends ConsumerState<SessionGate> {
  bool _showing = false;

  Future<void> _show() async {
    if (_showing) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    _showing = true;
    final login = await showAppSheet<bool>(
      ctx,
      title: Ar.sessionExpiredTitle,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(Ar.sessionExpiredBody, style: WexText.body),
          const SizedBox(height: 16),
          PrimaryButton(Ar.loginAgain,
              onPressed: () => Navigator.of(c).pop(true)),
          const SizedBox(height: 8),
          SecondaryButton(Ar.notNow,
              onPressed: () => Navigator.of(c).pop(false)),
        ]),
      ),
    );
    _showing = false;
    if (login == true) unawaited(appRouter.push<void>('/login'));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(authControllerProvider.select((s) => s.expiredCount),
        (prev, next) {
      if (next > (prev ?? 0)) unawaited(_show());
    });
    return widget.child;
  }
}
