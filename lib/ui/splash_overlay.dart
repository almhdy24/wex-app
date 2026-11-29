import 'package:flutter/material.dart';
import '../core/design/colors.g.dart';
import 'motion_widgets.dart';

/// Brand reveal over the first frames: paper background (same as the native splash), the W drawn
/// in 600 ms and the sun dot popping, then a 200 ms fade into the app. Shown once per launch.
class SplashOverlay extends StatefulWidget {
  final Widget child;
  const SplashOverlay({super.key, required this.child});
  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: _done,
            child: AnimatedOpacity(
              opacity: _done ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: ColoredBox(
                color: WexColors.paper,
                child: Center(
                  child: DrawnBrandSymbol(
                    size: 96,
                    onDone: () => Future<void>.delayed(
                        const Duration(milliseconds: 150), () {
                      if (mounted) setState(() => _done = true);
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
}
