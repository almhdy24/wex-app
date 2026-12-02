import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/app_gate/app_banner_slot.dart';
import '../../features/app_update/presentation/update_prompt_host.dart';
import '../../features/compare/presentation/compare_widgets.dart';
import '../../features/push/first_launch_prompt.dart';
import '../../ui/bottom_nav.dart';

/// Tab shell: IndexedStack branches + [compare tray, banner slot, bottom nav] in one Column. Switching tabs is a 200ms fade-through.
class WexScaffoldShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const WexScaffoldShell({super.key, required this.shell});

  @override
  Widget build(BuildContext context) {
    final current = shell.currentIndex;
    return Scaffold(
      // StackFit.expand: the tabs fill the body. (With loose fit and only Positioned.fill content
      // next to the zero-size prompt below, the Stack collapsed to 0x0 and every tab was blank.)
      body: Stack(fit: StackFit.expand, children: [
        _TabFade(index: current, child: shell),
        // Zero-size: asks for notification permission once, after the splash.
        const FirstLaunchPushPrompt(),
        // Zero-size: the optional-update sheet (home only, never over checkout).
        const UpdatePromptHost(),
      ]),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const CompareTray(),
        // The one banner (offline / update): a layout child directly above the nav.
        const AppBannerSlot(),
        AppBottomNav(
          index: current,
          onTap: (i) => shell.goBranch(i, initialLocation: i == current),
        ),
      ]),
    );
  }
}

class _TabFade extends StatefulWidget {
  final int index;
  final Widget child;
  const _TabFade({required this.index, required this.child});
  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200), value: 1);

  @override
  void didUpdateWidget(covariant _TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index &&
        !MediaQuery.of(context).disableAnimations) {
      _c.forward(from: 0.3);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Curves.easeOutCubic),
      child: widget.child);
}
