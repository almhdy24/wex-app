import 'package:flutter/material.dart';
import '../core/design/palette.dart';
import 'bottom_nav.dart' show kBottomNavHeight;
import 'elevation.dart';

/// Every screen goes through this. It owns the bottom inset (safe area + breathing room)
/// so the last item of any scroll view is never hidden behind the nav / sticky bar.
class AppScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;

  /// Sticky bottom bar (e.g. total + CTA). Gets the floating shadow and the safe-area inset.
  final Widget? bottomBar;

  /// An AppBanner (or nothing) laid out directly above [bottomBar]; never an overlay.
  final Widget? bottomBanner;
  const AppScaffold(
      {super.key,
      this.appBar,
      required this.body,
      this.bottomBar,
      this.bottomBanner});

  /// Room every scroll view keeps under its last item: the bottom nav (64) plus the device's
  /// safe inset, so a card is never cut by the nav or the gesture bar.
  static double bottomClearance(BuildContext context) =>
      kBottomNavHeight + MediaQuery.viewPaddingOf(context).bottom;

  /// Padding for ListView / CustomScrollView / SingleChildScrollView inside [body]; the bottom is
  /// [bottomClearance] plus [extra].
  static EdgeInsets listPadding(BuildContext context,
          {double top = 0, double horizontal = 16, double extra = 0}) =>
      EdgeInsets.fromLTRB(
          horizontal, top, horizontal, extra + bottomClearance(context));

  @override
  Widget build(BuildContext context) => Scaffold(
        // The keyboard shrinks the body; a sticky [bottomBar] rides above it.
        resizeToAvoidBottomInset: true,
        backgroundColor: context.wex.bg,
        appBar: appBar,
        body: body,
        bottomNavigationBar: bottomBar == null && bottomBanner == null
            ? null
            : Column(mainAxisSize: MainAxisSize.min, children: [
                if (bottomBanner != null) bottomBanner!,
                if (bottomBar != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                        color: context.wex.surface, boxShadow: Elev.float),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          child: bottomBar),
                    ),
                  ),
              ]),
      );
}
