import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/design/palette.dart';
import '../core/design/spacing.dart';
import '../core/design/typography.dart';
import '../core/errors/failure.dart';
import '../core/strings.dart';
import 'elevation.dart';
import 'error_details_sheet.dart';
import 'icons.dart';

enum ToastType { success, info, warning, error }

/// U+2060 WORD JOINER between the last word and the final full stop: the period never wraps alone onto its own line.
String joinFinalPeriod(String s) {
  const wj = '\u2060';
  final t = s.trimRight();
  if (t.length < 2 || !t.endsWith('.')) return s;
  final body = t.substring(0, t.length - 1);
  return body.endsWith(wj) ? s : '$body$wj.';
}

/// A toast is one short sentence: at most this many characters.
const int kToastMaxChars = 70;

/// Shortens [s] to [kToastMaxChars]: keeps whole leading sentences that fit, otherwise cuts at
/// the last word boundary. Always ends with a full stop. Short messages are returned unchanged.
String shortenToast(String s) {
  final t = s.trim();
  if (t.length <= kToastMaxChars) return s;
  final window = t.substring(0, kToastMaxChars);
  final stops = [for (final m in RegExp(r'[.؟?!]').allMatches(window)) m.end];
  if (stops.isNotEmpty && stops.last >= 12) {
    return window.substring(0, stops.last);
  }
  final cut = window.lastIndexOf(' ');
  final body = (cut > 12 ? window.substring(0, cut) : window)
      .replaceAll(RegExp(r'[\s،,:؛-]+$'), '');
  return '$body.';
}

/// Why a toast went away (undo flows commit on anything except [action]).
enum ToastClose { timeout, dismissed, action, replaced }

class ToastAction {
  final String label;
  final VoidCallback onPressed;
  const ToastAction(this.label, this.onPressed);
}

/// The only way to give transient feedback (SnackBar / ScaffoldMessenger are banned).
///
/// Rendered in the root Navigator's overlay, anchored under the status bar, so it never covers
/// the bottom nav, a sticky CTA or the keyboard. One toast at a time: a new one replaces the
/// current one, an identical message is deduplicated (its timer restarts).
abstract final class AppToast {
  /// Set once by the app (root navigator key); lets non-widget code show toasts.
  static GlobalKey<NavigatorState>? navigatorKey;

  static const successDuration = Duration(seconds: 3);
  static const errorDuration = Duration(seconds: 5);
  static const undoDuration = Duration(seconds: 8);

  static _Active? _current;

  static void success(BuildContext? context, String message,
          {ToastAction? action}) =>
      show(context, message, type: ToastType.success, action: action);

  static void info(BuildContext? context, String message,
          {ToastAction? action}) =>
      show(context, message, type: ToastType.info, action: action);

  static void warning(BuildContext? context, String message,
          {ToastAction? action}) =>
      show(context, message, type: ToastType.warning, action: action);

  static void error(BuildContext? context, String message,
          {ToastAction? action}) =>
      show(context, message, type: ToastType.error, action: action);

  /// Support WhatsApp number for the error details sheet (set once by the app; null = no WhatsApp button).
  static String Function()? supportNumber;

  /// Toast for a typed [Failure]: ONE short sentence, never the request id. Retry when it makes sense,
  /// otherwise "التفاصيل" (a sheet with the copyable id) when the server gave a reference.
  static void failure(BuildContext? context, Failure failure,
      {VoidCallback? onRetry}) {
    final ref = failure.reference ?? failure.requestId;
    ToastAction? details;
    if (ref != null) {
      details = ToastAction(Ar.errDetails, () {
        final ctx = navigatorKey?.currentContext ?? context;
        if (ctx == null || !ctx.mounted) return;
        showErrorDetails(ctx, ref, whatsapp: supportNumber?.call() ?? '');
      });
    }
    // Retryable: Retry first, details always one tap away (the customer needs the id).
    final retry = onRetry != null && failure.retryable
        ? ToastAction(Ar.retry, onRetry)
        : null;
    final action = retry ?? details;
    final second = retry != null ? details : null;
    show(context, failure.message,
        type: failure is MailUnavailableFailure
            ? ToastType.warning
            : ToastType.error,
        action: action,
        secondaryAction: second,
        duration: ref != null ? const Duration(seconds: 8) : null);
  }

  /// Undo toast: stays 8 s (paused while touched). [onClosed] reports why it ended, so the
  /// caller commits the change for everything but [ToastClose.action].
  static void undo(BuildContext? context, String message,
          {required VoidCallback onUndo,
          void Function(ToastClose reason)? onClosed}) =>
      show(context, message,
          type: ToastType.info,
          action: ToastAction(Ar.undo, onUndo),
          duration: undoDuration,
          onClosed: onClosed);

  static void show(
    BuildContext? context,
    String message, {
    ToastType type = ToastType.info,
    ToastAction? action,
    ToastAction? secondaryAction,
    Duration? duration,
    void Function(ToastClose reason)? onClosed,
  }) {
    message = joinFinalPeriod(shortenToast(message));
    final overlay = _overlayFor(context);
    if (overlay == null) {
      onClosed?.call(ToastClose.replaced);
      return;
    }
    final cur = _current;
    if (cur != null &&
        !cur.closed &&
        cur.message == message &&
        cur.type == type &&
        action == null &&
        cur.hasNoAction) {
      cur.key.currentState?.restart();
      return;
    }
    cur?.close(ToastClose.replaced, immediate: true);
    final d =
        duration ?? (type == ToastType.error ? errorDuration : successDuration);
    final active = _Active(message, type, action != null, onClosed);
    active.entry = OverlayEntry(
      builder: (_) => _ToastView(
        key: active.key,
        message: message,
        type: type,
        action: action,
        secondaryAction: secondaryAction,
        duration: d,
        onClose: active.close,
      ),
    );
    _current = active;
    overlay.insert(active.entry);
    if (type == ToastType.error) HapticFeedback.mediumImpact();
  }

  /// Removes the current toast (e.g. when leaving a screen).
  static void dismiss() => _current?.close(ToastClose.dismissed);

  static OverlayState? _overlayFor(BuildContext? context) {
    if (context != null && context.mounted) {
      final o = Overlay.maybeOf(context, rootOverlay: true);
      if (o != null) return o;
    }
    return navigatorKey?.currentState?.overlay;
  }

  /// Test hook: forget any toast left over from a previous test.
  @visibleForTesting
  static void reset() => _current = null;
}

class _Active {
  final String message;
  final ToastType type;
  final bool hasNoAction;
  final void Function(ToastClose reason)? onClosed;
  final key = GlobalKey<_ToastViewState>();
  late final OverlayEntry entry;
  bool closed = false;

  _Active(this.message, this.type, bool hasAction, this.onClosed)
      : hasNoAction = !hasAction;

  void close(ToastClose reason, {bool immediate = false}) {
    if (closed) return;
    closed = true;
    if (identical(AppToast._current, this)) AppToast._current = null;
    onClosed?.call(reason);
    final state = key.currentState;
    if (immediate || state == null) {
      if (entry.mounted) entry.remove();
      return;
    }
    unawaited(state.animateOut().whenComplete(() {
      if (entry.mounted) entry.remove();
    }));
  }
}

class _ToastView extends StatefulWidget {
  final String message;
  final ToastType type;
  final ToastAction? action;
  final ToastAction? secondaryAction;
  final Duration duration;
  final void Function(ToastClose reason) onClose;
  const _ToastView({
    super.key,
    required this.message,
    required this.type,
    required this.action,
    this.secondaryAction,
    required this.duration,
    required this.onClose,
  });

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 120));
  Timer? _timer;

  /// Time the toast has been on screen while NOT held. Counted in 100 ms ticks (not wall
  /// clock), so pausing while touched is exact and deterministic.
  Duration _shown = Duration.zero;
  static const _tick = Duration(milliseconds: 100);
  Offset _drag = Offset.zero;
  bool _reduce = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_anim.status == AnimationStatus.dismissed) {
      _reduce ? _anim.value = 1 : unawaited(_anim.forward());
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (t) {
      _shown += _tick;
      if (_shown >= widget.duration) {
        t.cancel();
        widget.onClose(ToastClose.timeout);
      }
    });
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
  }

  void _resume() {
    if (_timer != null) return;
    // Give the reader at least one more second after letting go.
    final latest = widget.duration - const Duration(seconds: 1);
    if (_shown > latest) _shown = latest;
    _startTimer();
  }

  /// Same message shown again: keep the card, restart the countdown.
  void restart() {
    _shown = Duration.zero;
    _startTimer();
  }

  Future<void> animateOut() async {
    _timer?.cancel();
    if (!mounted) return;
    if (_reduce) {
      _anim.value = 0;
      return;
    }
    await _anim.reverse();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  (Color bg, Color fg, IconData icon) _look(BuildContext context) {
    final p = context.wex;
    switch (widget.type) {
      case ToastType.success:
        return (p.successBg, p.successText, LucideIcons.circleCheck);
      case ToastType.info:
        return (p.primarySoft, p.onPrimarySoft, LucideIcons.info);
      case ToastType.warning:
        return (p.accentSoft, p.accentInk, LucideIcons.triangleAlert);
      case ToastType.error:
        return (p.dangerBg, p.dangerText, LucideIcons.circleAlert);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = _look(context);
    // Real status-bar inset (the app may have removed it from MediaQuery for a top banner).
    final top = MediaQueryData.fromView(View.of(context)).padding.top;
    final isError = widget.type == ToastType.error;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
        boxShadow: Elev.toast,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 20, color: fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.message,
                    style: WexText.body.copyWith(color: fg)),
              ),
              if (isError) ...[
                const SizedBox(width: 4),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: Ar.toastClose,
                    onPressed: () => widget.onClose(ToastClose.dismissed),
                    icon: Icon(LucideIcons.x, size: 20, color: fg),
                  ),
                ),
              ],
            ]),
            if (widget.action != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    for (final a in [widget.action!, widget.secondaryAction])
                      if (a != null)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: fg,
                            minimumSize: const Size(48, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () {
                            widget.onClose(ToastClose.action);
                            a.onPressed();
                          },
                          child: Text(a.label,
                              style: WexText.titleM.copyWith(
                                  fontSize: 15, height: 22 / 15, color: fg)),
                        ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    return Positioned(
      top: top + 8,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, child) {
              final t = Curves.easeOutCubic.transform(_anim.value);
              return Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: _drag + Offset(0, (1 - t) * -24),
                  child: child,
                ),
              );
            },
            child: Semantics(
              liveRegion: true,
              container: true,
              onDismiss: () => widget.onClose(ToastClose.dismissed),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => _pause(),
                onTapCancel: _resume,
                onTap: () => widget.onClose(ToastClose.dismissed),
                onPanStart: (_) => _pause(),
                onPanUpdate: (d) => setState(() => _drag += d.delta),
                onPanEnd: (d) {
                  final v = d.velocity.pixelsPerSecond;
                  final swiped = _drag.dy < -24 ||
                      _drag.dx.abs() > 64 ||
                      v.dy < -400 ||
                      v.dx.abs() > 500;
                  if (swiped) {
                    widget.onClose(ToastClose.dismissed);
                  } else {
                    setState(() => _drag = Offset.zero);
                    _resume();
                  }
                },
                onPanCancel: () {
                  setState(() => _drag = Offset.zero);
                  _resume();
                },
                child: Material(type: MaterialType.transparency, child: card),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
