import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/design/palette.dart';
import '../core/design/typography.dart';
import 'elevation.dart';
import 'icons.dart';

/// Height of the bottom nav (without the safe-area inset).
const double kBottomNavHeight = 64;

class NavItem {
  final IconData icon;
  final String label;
  const NavItem(this.icon, this.label);
}

const navItems = [
  NavItem(LucideIcons.house, 'الرئيسية'),
  NavItem(LucideIcons.store, 'المتجر'),
  NavItem(LucideIcons.package, 'طلباتي'),
  NavItem(LucideIcons.user, 'حسابي'),
];

/// Custom bottom nav: 64px + safe inset, floating shadow, labels always visible. One 3px navy bar
/// SLIDES between tabs (240ms); the active icon pops 1.0 -> 1.12 -> 1.0 (180ms). An unread dot sits on
/// the account tab. No Material NavigationBar, no pill indicator.
class AppBottomNav extends ConsumerWidget {
  final int index;
  final ValueChanged<int> onTap;
  const AppBottomNav({super.key, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    final reduce = MediaQuery.of(context).disableAnimations;
    return DecoratedBox(
      decoration:
          BoxDecoration(color: context.wex.surface, boxShadow: Elev.float),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: kBottomNavHeight,
          child: LayoutBuilder(builder: (context, c) {
            final cell = c.maxWidth / navItems.length;
            return Stack(children: [
              // Sliding indicator (start-based so it mirrors in RTL).
              AnimatedPositionedDirectional(
                duration:
                    reduce ? Duration.zero : const Duration(milliseconds: 240),
                curve: const Cubic(0.2, 0, 0, 1),
                top: 0,
                start: cell * index + (cell - 32) / 2,
                width: 32,
                height: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.wex.primary,
                    borderRadius:
                        const BorderRadius.vertical(bottom: Radius.circular(3)),
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < navItems.length; i++)
                  Expanded(
                    child: _NavCell(
                      item: navItems[i],
                      active: i == index,
                      showDot: i == navItems.length - 1 && unread > 0,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTap(i);
                      },
                    ),
                  ),
              ]),
            ]);
          }),
        ),
      ),
    );
  }
}

class _NavCell extends StatelessWidget {
  final NavItem item;
  final bool active;
  final bool showDot;
  final VoidCallback onTap;
  const _NavCell(
      {required this.item,
      required this.active,
      required this.showDot,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = active ? context.wex.text : context.wex.muted;
    final reduce = MediaQuery.of(context).disableAnimations;
    final icon = Stack(clipBehavior: Clip.none, children: [
      Icon(item.icon, size: 24, color: color),
      if (showDot)
        PositionedDirectional(
          top: -1,
          end: -3,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: context.wex.primary, shape: BoxShape.circle),
          ),
        ),
    ]);
    return Semantics(
      button: true,
      selected: active,
      label: showDot ? '${item.label}، يوجد إشعارات جديدة' : item.label,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Pop when it becomes active (keyed so the animation restarts on each activation).
            active && !reduce
                ? TweenAnimationBuilder<double>(
                    key: const ValueKey('pop'),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 180),
                    builder: (_, t, child) => Transform.scale(
                        scale: 1 + 0.12 * math.sin(math.pi * t), child: child),
                    child: icon,
                  )
                : icon,
            const SizedBox(height: 2),
            Text(item.label,
                maxLines: 1,
                style: WexText.label.copyWith(
                    fontSize: 12,
                    color: color,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}
