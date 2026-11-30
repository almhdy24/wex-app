import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../app/providers.dart';
import '../core/auth/auth_controller.dart';
import '../core/design/colors.g.dart';
import '../core/design/typography.dart';
import '../core/strings.dart';
import '../features/app_gate/app_config_controller.dart';
import 'gradients.dart';

/// Timeline of the launch splash (Phase 4.9). Durations follow the 120/200/320 ms motion rule;
/// everything uses easeOutCubic. Intro 900 ms, hand-off 320 ms: with data ready the whole
/// splash is over in 1.22 s (budget 1.4 s).
abstract final class SplashTiming {
  /// W stroke draw.
  static const stroke = Duration(milliseconds: 320);

  /// Sun dot soft pop (starts just before the stroke ends).
  static const dotAt = Duration(milliseconds: 300);
  static const dot = Duration(milliseconds: 200);

  /// Wordmark fade + rise.
  static const wordAt = Duration(milliseconds: 480);
  static const word = Duration(milliseconds: 320);

  /// Tagline fade.
  static const tagAt = Duration(milliseconds: 700);
  static const tag = Duration(milliseconds: 200);

  /// The gradient fades in over the flat native splash colour.
  static const gradientFade = Duration(milliseconds: 200);

  static const intro = Duration(milliseconds: 900);
  static const exit = Duration(milliseconds: 320);

  /// Never leave before this (the intro) and never wait longer than [maxHold] for data.
  static const minHold = Duration(milliseconds: 900);
  static const maxHold = Duration(milliseconds: 2000);

  /// Reduce motion: static logo, short hold, 120 ms fade.
  static const reducedHold = Duration(milliseconds: 300);
  static const reducedExit = Duration(milliseconds: 120);
}

/// True when the launch data the first screen needs is there: /app-config (cached or fresh, or
/// its own timeout) and the stored session restore. Failures never keep this false: both
/// controllers flip to ready on error too, and [SplashTiming.maxHold] caps the wait anyway.
bool splashDataReady(AppConfigState cfg, AuthState auth) =>
    cfg.ready && auth.bootstrapped;

/// Brand reveal over the first frames; see [SplashStage]. Reads the providers, the stage
/// itself is provider-free so it can be tested on its own.
class SplashOverlay extends ConsumerWidget {
  final Widget child;
  const SplashOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = splashDataReady(
      ref.watch(appConfigProvider),
      ref.watch(authControllerProvider),
    );
    return SplashStage(ready: ready, child: child);
  }
}

enum _Phase { intro, exiting, done }

/// The splash itself: navy gradient (matching the native Android splash colour), the W drawn,
/// the sun dot popping, wordmark rising in, tagline fading in; then it holds until [ready]
/// (at least [SplashTiming.minHold], at most [SplashTiming.maxHold]) and hands off to [child]
/// with a fade and a small scale. With animations disabled the finished logo shows at once and
/// only the short fade plays.
class SplashStage extends StatefulWidget {
  final Widget child;
  final bool ready;
  final VoidCallback? onFinished;
  const SplashStage({
    super.key,
    required this.child,
    required this.ready,
    this.onFinished,
  });
  @override
  State<SplashStage> createState() => _SplashStageState();
}

class _SplashStageState extends State<SplashStage>
    with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: SplashTiming.intro);
  late final AnimationController _exit =
      AnimationController(vsync: this, duration: SplashTiming.exit);
  Timer? _minTimer;
  Timer? _capTimer;
  bool _started = false;
  bool _reduced = false;
  bool _minElapsed = false;
  _Phase _phase = _Phase.intro;

  Animation<double> _at(Duration start, Duration len) {
    final total = SplashTiming.intro.inMicroseconds;
    return CurvedAnimation(
      parent: _intro,
      curve: Interval(
        start.inMicroseconds / total,
        (start + len).inMicroseconds / total,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  late final Animation<double> _gradient =
      _at(Duration.zero, SplashTiming.gradientFade);
  late final Animation<double> _stroke =
      _at(Duration.zero, SplashTiming.stroke);
  late final Animation<double> _dot = _at(SplashTiming.dotAt, SplashTiming.dot);
  late final Animation<double> _word =
      _at(SplashTiming.wordAt, SplashTiming.word);
  late final Animation<double> _tag = _at(SplashTiming.tagAt, SplashTiming.tag);
  late final Animation<double> _out =
      CurvedAnimation(parent: _exit, curve: Curves.easeOutCubic);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) {
      _intro.value = 1;
      _exit.duration = SplashTiming.reducedExit;
    } else {
      unawaited(_intro.forward());
    }
    _minTimer = Timer(
      _reduced ? SplashTiming.reducedHold : SplashTiming.minHold,
      () {
        _minElapsed = true;
        _maybeExit();
      },
    );
    // Hard cap: a slow or failing network never holds the app.
    _capTimer = Timer(SplashTiming.maxHold, _startExit);
  }

  @override
  void didUpdateWidget(SplashStage old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _maybeExit();
  }

  void _maybeExit() {
    if (_minElapsed && widget.ready) _startExit();
  }

  void _startExit() {
    if (!mounted || _phase != _Phase.intro) return;
    _minTimer?.cancel();
    _capTimer?.cancel();
    setState(() => _phase = _Phase.exiting);
    unawaited(_exit.forward().whenComplete(() {
      if (!mounted) return;
      setState(() => _phase = _Phase.done);
      widget.onFinished?.call();
    }));
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _capTimer?.cancel();
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (_phase != _Phase.done)
          Positioned.fill(child: _overlay(context))
        else
          const SizedBox.shrink(),
      ]);

  Widget _overlay(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final content = Material(
      type: MaterialType.transparency,
      child: MediaQuery.withClampedTextScaling(
        minScaleFactor: 1,
        maxScaleFactor: 1.2,
        child: _SplashArt(
          brightness: brightness,
          gradient: _gradient,
          stroke: _stroke,
          dot: _dot,
          word: _word,
          tag: _tag,
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
        // Light status and navigation icons on the navy backdrop while the splash is up.
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarContrastEnforced: false,
        ),
        child: IgnorePointer(
          // Taps are swallowed while the logo plays; they pass through during the hand-off.
          ignoring: _phase != _Phase.intro,
          child: AbsorbPointer(
            child: Semantics(
              container: true,
              label: Ar.appName,
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  key: const Key('splash-overlay'),
                  animation: _out,
                  builder: (context, child) => Opacity(
                    opacity: 1 - _out.value,
                    child: Transform.scale(
                      scale: _reduced ? 1 : 1 + 0.06 * _out.value,
                      child: child,
                    ),
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        ));
  }
}

class _SplashArt extends StatelessWidget {
  final Brightness brightness;
  final Animation<double> gradient, stroke, dot, word, tag;
  const _SplashArt({
    required this.brightness,
    required this.gradient,
    required this.stroke,
    required this.dot,
    required this.word,
    required this.tag,
  });

  static const _symbol = 120.0;

  @override
  Widget build(BuildContext context) => Stack(children: [
        // Same colour as the native splash, then the gradient fades in over it.
        Positioned.fill(
            child: ColoredBox(color: Gradients.splashBase(brightness))),
        Positioned.fill(
          child: FadeTransition(
            opacity: gradient,
            child: DecoratedBox(
                decoration:
                    BoxDecoration(gradient: Gradients.splash(brightness))),
          ),
        ),
        Positioned.fill(
          child: LayoutBuilder(builder: (context, c) {
            final mid = c.maxHeight / 2;
            return Stack(children: [
              // The symbol sits at the exact centre, like the native splash icon.
              Positioned(
                top: mid - _symbol / 2,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: _symbol,
                    height: _symbol,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const Key('splash-symbol'),
                        painter: _SplashSymbolPainter(stroke, dot),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: mid + _symbol / 2 + 16,
                left: 24,
                right: 24,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  FadeTransition(
                    key: const Key('splash-wordmark'),
                    opacity: word,
                    child: AnimatedBuilder(
                      animation: word,
                      builder: (_, child) => Transform.translate(
                          offset: Offset(0, 12 * (1 - word.value)),
                          child: child),
                      child: Text(
                        Ar.appName,
                        textAlign: TextAlign.center,
                        style: WexText.titleL.copyWith(
                            color: WexColors.surface,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FadeTransition(
                    key: const Key('splash-tagline'),
                    opacity: tag,
                    child: Text(
                      Ar.splashTagline,
                      textAlign: TextAlign.center,
                      style: WexText.body.copyWith(color: WexColors.navy100),
                    ),
                  ),
                ]),
              ),
            ]);
          }),
        ),
      ]);
}

/// The W (white, round caps and joins) drawn along its path, then the sun dot at its end,
/// scaling 0.6 to 1 with a fade. 64-unit grid like the brand symbol; no tile (the splash
/// backdrop is the tile).
class _SplashSymbolPainter extends CustomPainter {
  final Animation<double> stroke;
  final Animation<double> dot;
  _SplashSymbolPainter(this.stroke, this.dot)
      : super(repaint: Listenable.merge([stroke, dot]));

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 64;
    final path = Path()
      ..moveTo(13 * k, 19 * k)
      ..lineTo(23 * k, 45 * k)
      ..lineTo(32 * k, 27 * k)
      ..lineTo(41 * k, 45 * k)
      ..lineTo(51 * k, 19 * k);
    final metric = path.computeMetrics().first;
    final s = stroke.value.clamp(0.0, 1.0);
    if (s > 0) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * s),
        Paint()
          ..color = WexColors.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.4 * k
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    final d = dot.value.clamp(0.0, 1.0);
    if (d > 0) {
      canvas.drawCircle(
        Offset(51 * k, 19 * k),
        5.4 * k * (0.6 + 0.4 * d),
        Paint()..color = WexColors.sun500.withValues(alpha: d),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SplashSymbolPainter old) =>
      old.stroke != stroke || old.dot != dot;
}
