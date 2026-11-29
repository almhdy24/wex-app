import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../app/providers.dart';
import '../core/design/colors.g.dart';
import 'icons.dart';

/// Bell with an 8px unread dot (44px target). The bell wiggles once (400ms) when the unread count grows.
class NotifAction extends ConsumerStatefulWidget {
  const NotifAction({super.key});
  @override
  ConsumerState<NotifAction> createState() => _NotifActionState();
}

class _NotifActionState extends ConsumerState<NotifAction>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));
  int _last = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    if (unread > _last && !MediaQuery.of(context).disableAnimations) {
      _c.forward(from: 0);
    }
    _last = unread;
    return Semantics(
      button: true,
      label: unread > 0 ? 'الإشعارات، يوجد إشعارات جديدة' : 'الإشعارات',
      child: SizedBox(
        width: 44,
        height: 44,
        child: InkResponse(
          onTap: () => context.push('/notifications'),
          radius: 22,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedBuilder(
              animation: _c,
              builder: (_, child) => Transform.rotate(
                  angle:
                      0.35 * math.sin(_c.value * math.pi * 4) * (1 - _c.value),
                  child: child),
              child: const Icon(LucideIcons.bell,
                  size: 24, color: WexColors.ink900),
            ),
            if (unread > 0)
              PositionedDirectional(
                top: 9,
                end: 10,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: WexColors.navy600, shape: BoxShape.circle),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
