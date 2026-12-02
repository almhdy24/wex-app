import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/design/colors.g.dart';
import '../../core/design/palette.dart';
import '../../core/design/typography.dart';
import '../../core/errors/failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/network/api_exception.dart';
import '../../core/strings.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/app_toast.dart';
import '../../ui/app_top_bar.dart';
import '../../ui/brand_logo.dart';
import '../../ui/buttons.dart';
import '../../ui/form_kit.dart';
import 'otp_errors.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _emailFocus = FocusNode();
  bool _busyGoogle = false, _busyEmail = false;
  bool _emailMode = false;
  String? _emailError;

  @override
  void dispose() {
    _email.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    setState(() => _busyGoogle = true);
    final auth = ref.read(authControllerProvider.notifier);
    final outcome = await auth.signInWithGoogle();
    if (!mounted) return;
    setState(() => _busyGoogle = false);
    switch (outcome) {
      case GoogleOutcome.ok:
        context.pop();
      case GoogleOutcome.cancelled:
        break;
      case GoogleOutcome.failed:
        // Google itself did not give us an account or a token.
        AppToast.error(context, Ar.googleFailed);
      case GoogleOutcome.apiFailed:
        // Google was fine; OUR API refused or was unreachable: its message, and the request
        // id behind "التفاصيل" when it sent one.
        AppToast.failure(
            context, auth.lastGoogleFailure ?? const NetworkFailure(),
            onRetry: () => unawaited(_google()));
    }
  }

  Future<void> _sendCode() async {
    if (_busyEmail) return;
    final email = _email.text.trim();
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    if (!valid) {
      setState(() => _emailError = Ar.invalidEmail);
      _emailFocus.requestFocus();
      return;
    }
    setState(() {
      _busyEmail = true;
      _emailError = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).requestEmailOtp(email);
      if (!mounted) return;
      final done = await context
          .push<bool>('/verify?email=${Uri.encodeComponent(email)}');
      if (mounted && done == true) context.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      final err = classifyOtp(e.failure);
      final emailField = e.failure.fieldError('email');
      if (emailField != null) {
        setState(() => _emailError = emailField);
      } else {
        AppToast.failure(context, e.failure,
            onRetry: err.canRetry ? _sendCode : null);
      }
    } catch (e, st) {
      AppLog.e('requestEmailOtp failed', e, st);
      if (mounted) {
        AppToast.failure(context, UnknownFailure(newReference()),
            onRetry: _sendCode);
      }
    } finally {
      if (mounted) setState(() => _busyEmail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    return AppScaffold(
      appBar: const AppTopBar(),
      bottomBar: _emailMode
          ? PrimaryButton(Ar.sendCode,
              loading: _busyEmail, onPressed: _sendCode)
          : null,
      body: FormScroll(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Center(child: BrandSymbol(size: 64)),
          const SizedBox(height: 16),
          const Text(Ar.loginTitle,
              textAlign: TextAlign.center, style: WexText.titleL),
          const SizedBox(height: 8),
          Text(Ar.loginSubtitle, textAlign: TextAlign.center, style: p.bodyS),
          const SizedBox(height: 32),
          _GoogleButton(busy: _busyGoogle, onPressed: _google),
          const SizedBox(height: 12),
          if (!_emailMode)
            TextButton(
              style:
                  TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () {
                setState(() => _emailMode = true);
                _emailFocus.requestFocus();
              },
              child: const Text(Ar.emailLogin),
            )
          else ...[
            Row(children: [
              const Expanded(child: Divider()),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(Ar.orWord, style: p.bodyS)),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: 12),
            AutofillGroup(
              child: TextField(
                controller: _email,
                focusNode: _emailFocus,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                scrollPadding: fieldScrollPadding(context),
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'\s'))
                ],
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
                onSubmitted: (_) => _sendCode(),
                decoration: InputDecoration(
                    hintText: Ar.emailHint, errorText: _emailError),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(Ar.termsNote, textAlign: TextAlign.center, style: p.label),
        ],
      ),
    );
  }
}

/// Google sign-in. The label stays laid out while loading, so the button never changes width.
class _GoogleButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const _GoogleButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    return SizedBox(
      height: 56,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: p.surface,
          disabledBackgroundColor: p.surface,
          foregroundColor: p.text,
          disabledForegroundColor: p.text,
          side: BorderSide(color: p.line),
          minimumSize: const Size.fromHeight(56),
        ),
        child: Stack(alignment: Alignment.center, children: [
          Opacity(
            opacity: busy ? 0 : 1,
            child: const Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _GoogleG(),
                  SizedBox(width: 12),
                  Flexible(
                    child: Text(Ar.googleContinue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
          ),
          if (busy)
            const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
      ),
    );
  }
}

/// Simple Google "G" mark (brand colours).
class _GoogleG extends StatelessWidget {
  const _GoogleG();
  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 20,
        height: 20,
        child: CustomPaint(painter: _GPainter()),
      );
}

class _GPainter extends CustomPainter {
  const _GPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.22
      ..strokeCap = StrokeCap.butt;
    void arc(double start, double sweep, Color col) {
      paint.color = col;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * 0.78), start, sweep,
          false, paint);
    }

    arc(-0.35, 1.2, WexColors.googleBlue);
    arc(0.85, 1.4, WexColors.googleGreen);
    arc(2.25, 1.4, WexColors.googleYellow);
    arc(3.65, 1.4, WexColors.googleRed);
    // crossbar
    final bar = Paint()
      ..color = WexColors.googleBlue
      ..style = PaintingStyle.fill;
    canvas.drawRect(
        Rect.fromLTWH(
            c.dx, c.dy - size.height * 0.08, r * 0.82, size.height * 0.16),
        bar);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
