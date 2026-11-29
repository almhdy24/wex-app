import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/design/colors.g.dart';

bool _reduced(BuildContext c) => MediaQuery.of(c).disableAnimations;

Path _wPath(double k) => Path()
  ..moveTo(13 * k, 19 * k)
  ..lineTo(23 * k, 45 * k)
  ..lineTo(32 * k, 27 * k)
  ..lineTo(41 * k, 45 * k)
  ..lineTo(51 * k, 19 * k);

/// Splash symbol: the W is drawn in 600 ms, then the sun dot pops (scale 0 to 1.25 to 1, 200 ms).
/// With animations disabled it renders the finished symbol at once.
class DrawnBrandSymbol extends StatefulWidget {
  final double size;
  final VoidCallback? onDone;
  const DrawnBrandSymbol({super.key, this.size = 96, this.onDone});
  @override
  State<DrawnBrandSymbol> createState() => _DrawnBrandSymbolState();
}

class _DrawnBrandSymbolState extends State<DrawnBrandSymbol>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 800));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduced(context)) {
      _c.value = 1;
      widget.onDone?.call();
    } else {
      _c.forward().whenComplete(() => widget.onDone?.call());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(painter: _DrawnPainter(_c.value)),
        ),
      );
}

class _DrawnPainter extends CustomPainter {
  final double t; // 0..1 over 800 ms: stroke 0..0.75, dot 0.75..1
  _DrawnPainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 64;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(18 * k)),
      Paint()..color = WexColors.navy600,
    );
    final stroke = Curves.easeInOutCubic.transform((t / 0.75).clamp(0.0, 1.0));
    final full = _wPath(k);
    final metric = full.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * stroke),
      Paint()
        ..color = WexColors.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.4 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final d = ((t - 0.75) / 0.25).clamp(0.0, 1.0);
    if (d > 0) {
      final scale = d < 0.6 ? d / 0.6 * 1.25 : 1.25 - (d - 0.6) / 0.4 * 0.25;
      canvas.drawCircle(Offset(51 * k, 19 * k), 5.4 * k * scale,
          Paint()..color = WexColors.sun500);
    }
  }

  @override
  bool shouldRepaint(covariant _DrawnPainter old) => old.t != t;
}

/// Success mark for a placed order: the circle and check are drawn over 500 ms.
class SuccessCheck extends StatefulWidget {
  final double size;
  const SuccessCheck({super.key, this.size = 56});
  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _CheckPainter(_c.value))),
      );
}

class _CheckPainter extends CustomPainter {
  final double t;
  _CheckPainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final ring = Paint()
      ..color = WexColors.success
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.07
      ..strokeCap = StrokeCap.round;
    final ringT = Curves.easeOut.transform((t / 0.6).clamp(0.0, 1.0));
    canvas.drawArc(
        Rect.fromCircle(center: Offset(r, r), radius: r - ring.strokeWidth),
        -math.pi / 2,
        2 * math.pi * ringT,
        false,
        ring);
    final checkT = Curves.easeOut.transform(((t - 0.5) / 0.5).clamp(0.0, 1.0));
    if (checkT > 0) {
      final s = size.width;
      final path = Path()
        ..moveTo(s * 0.30, s * 0.52)
        ..lineTo(s * 0.45, s * 0.66)
        ..lineTo(s * 0.72, s * 0.37);
      final m = path.computeMetrics().first;
      canvas.drawPath(m.extractPath(0, m.length * checkT), ring);
    }
  }

  @override
  bool shouldRepaint(covariant _CheckPainter old) => old.t != t;
}

/// Timeline node entrance: nodes fill in sequence (80 ms apart); the current node pulses twice.
class NodeReveal extends StatefulWidget {
  final int index;
  final bool pulse;
  final Widget child;
  const NodeReveal(
      {super.key,
      required this.index,
      required this.child,
      this.pulse = false});
  @override
  State<NodeReveal> createState() => _NodeRevealState();
}

class _NodeRevealState extends State<NodeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduced(context)) {
      _c.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: 80 * widget.index), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.value;
          final appear = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
          var scale = 0.6 + 0.4 * appear;
          if (widget.pulse && t > 0.3) {
            // two pulses between 0.3 and 1.0
            scale *= 1 + 0.12 * math.sin(((t - 0.3) / 0.7) * 4 * math.pi).abs();
          }
          return Opacity(
              opacity: appear,
              child: Transform.scale(scale: scale, child: child));
        },
      );
}
