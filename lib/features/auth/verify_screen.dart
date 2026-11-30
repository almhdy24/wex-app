import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/design/palette.dart';
import '../../core/design/typography.dart';
import '../../core/errors/failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/network/api_exception.dart';
import '../../core/strings.dart';
import '../../core/utils/ascii_digits.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/app_toast.dart';
import '../../ui/app_top_bar.dart';
import '../../ui/buttons.dart';
import '../../ui/form_kit.dart';
import 'otp_errors.dart';

const _codeLength = 6;
const _resendSeconds = 60;

class VerifyScreen extends ConsumerStatefulWidget {
  final String email;
  const VerifyScreen({super.key, required this.email});
  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _codeFocus = FocusNode();
  final _nameFocus = FocusNode();
  bool _busy = false, _needName = false, _resending = false;
  String? _error;
  int _resendIn = _resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startResend();
  }

  void _startResend([int seconds = _resendSeconds]) {
    _timer?.cancel();
    setState(() => _resendIn = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _name.dispose();
    _codeFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = _code.text;
    if (code.length != _codeLength) {
      setState(() => _error = Ar.verifyCodeLen);
      _codeFocus.requestFocus();
      return;
    }
    if (_needName && _name.text.trim().isEmpty) {
      setState(() => _error = Ar.nameNeeded);
      _nameFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).verifyEmailOtp(
          email: widget.email,
          code: code,
          name: _needName ? _name.text.trim() : null);
      if (!mounted) return;
      // Back to whatever opened the login (checkout, wishlist, notifications...).
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final err = classifyOtp(e.failure);
      switch (err.issue) {
        case OtpIssue.nameRequired:
          setState(() {
            _needName = true;
            _error = err.message;
          });
          _nameFocus.requestFocus();
        case OtpIssue.invalid:
          setState(() => _error = err.message);
          _code.clear();
          _codeFocus.requestFocus();
        case OtpIssue.tooManyAttempts:
          setState(() => _error = err.message);
          _code.clear();
        case OtpIssue.rateLimited:
        case OtpIssue.mailUnavailable:
        case OtpIssue.other:
          AppToast.failure(context, e.failure,
              onRetry: err.canRetry ? _submit : null);
      }
    } catch (e, st) {
      AppLog.e('verifyEmailOtp failed', e, st);
      if (mounted) {
        AppToast.failure(context, UnknownFailure(newReference()),
            onRetry: _submit);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_resending || _resendIn > 0) return;
    setState(() => _resending = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .requestEmailOtp(widget.email);
      if (!mounted) return;
      setState(() => _error = null);
      _startResend();
      AppToast.success(context, Ar.otpResent);
    } on ApiException catch (e) {
      if (!mounted) return;
      final err = classifyOtp(e.failure);
      final f = e.failure;
      if (f is RateLimitedFailure && f.retryAfter != null) {
        _startResend(f.retryAfter!.inSeconds.clamp(1, 3600));
      }
      AppToast.failure(context, f, onRetry: err.canRetry ? _resend : null);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.wex;
    return AppScaffold(
      appBar: const AppTopBar(),
      bottomBar:
          PrimaryButton(Ar.confirmLogin, loading: _busy, onPressed: _submit),
      body: FormScroll(
        children: [
          const SizedBox(height: 12),
          const Text(Ar.verifyTitle,
              textAlign: TextAlign.center, style: WexText.titleL),
          const SizedBox(height: 8),
          Text(Ar.verifySentTo(widget.email),
              textAlign: TextAlign.center, style: p.bodyS),
          const SizedBox(height: 24),
          AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _code,
                    focusNode: _codeFocus,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    textInputAction:
                        _needName ? TextInputAction.next : TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    maxLength: _codeLength,
                    scrollPadding: fieldScrollPadding(context),
                    style: WexText.titleL.copyWith(letterSpacing: 10),
                    inputFormatters: [
                      TextInputFormatter.withFunction((old, v) {
                        final d = toAsciiDigits(v.text)
                            .replaceAll(RegExp(r'[^0-9]'), '');
                        final cut = d.length > _codeLength
                            ? d.substring(0, _codeLength)
                            : d;
                        return TextEditingValue(
                            text: cut,
                            selection:
                                TextSelection.collapsed(offset: cut.length));
                      }),
                    ],
                    onChanged: (v) {
                      if (_error != null) setState(() => _error = null);
                      if (v.length == _codeLength && !_needName) _submit();
                    },
                    onSubmitted: (_) =>
                        _needName ? _nameFocus.requestFocus() : _submit(),
                    decoration: const InputDecoration(
                        counterText: '', hintText: '------'),
                  ),
                ),
                if (_needName) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _name,
                    focusNode: _nameFocus,
                    keyboardType: TextInputType.name,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    scrollPadding: fieldScrollPadding(context),
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(labelText: Ar.nameHint),
                  ),
                ],
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: WexText.bodyS.copyWith(color: p.dangerText)),
              ),
            ),
          const SizedBox(height: 16),
          Center(
            child: _resendIn > 0
                ? Text(Ar.resendCountdown(_resendIn), style: p.bodyS)
                : TextButton(
                    onPressed: _resending ? null : _resend,
                    child: const Text(Ar.resend)),
          ),
        ],
      ),
    );
  }
}
