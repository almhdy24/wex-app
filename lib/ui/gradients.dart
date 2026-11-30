import 'package:flutter/widgets.dart';
import '../core/design/colors.g.dart';

/// The ONLY gradient in the product (promo "ink" theme, login hero).
abstract final class Gradients {
  static const hero = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [WexColors.heroFrom, WexColors.heroTo],
  );

  /// Launch splash backdrop: the hero gradient in light mode; in dark mode the same navy
  /// family one step deeper (starts at the dark background). Both start at the colour of the
  /// native Android splash (`wex_splash_bg`, see [splashBase]) so there is no colour flash.
  static LinearGradient splash(Brightness b) => b == Brightness.dark
      ? const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [WexDark.bg, WexColors.heroFrom],
        )
      : hero;

  /// Flat colour of the native splash for [b] (the gradient fades in over it).
  static Color splashBase(Brightness b) =>
      b == Brightness.dark ? WexDark.bg : WexColors.heroFrom;
}

/// Horizontal scroller edge fade (so clipped chips read as "scrollable", not as a bug).
class EdgeFade extends StatelessWidget {
  final Widget child;
  const EdgeFade({super.key, required this.child});
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          colors: [
            WexColors.surface.withValues(alpha: 0),
            WexColors.surface,
            WexColors.surface,
            WexColors.surface.withValues(alpha: 0)
          ],
          stops: const [0, 0.03, 0.97, 1],
        ).createShader(r),
        child: child,
      );
}
