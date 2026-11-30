import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/strings.dart';
import '../../../core/utils/ascii_digits.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/form_kit.dart';
import '../../../ui/icons.dart';
import '../domain/account_deletion.dart';
import 'account_controllers.dart';

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  late final String _email;
  late final bool _google;

  @override
  void initState() {
    super.initState();
    // Captured now: the session is gone once the request succeeds.
    final u = ref.read(authControllerProvider).user;
    _email = u?.email ?? '';
    _google = u?.googleLinked ?? false;
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _confirmCode() async {
    final ok = await ref
        .read(deletionControllerProvider.notifier)
        .confirmWithCode(_code.text);
    if (!ok && mounted) _codeFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(deletionControllerProvider);
    // Errors without a field of their own are shown as a toast; `code` errors stay inline.
    ref.listen(deletionControllerProvider, (prev, next) {
      final f = next.error;
      if (f != null && f != prev?.error && f.fieldError('code') == null) {
        AppToast.failure(context, f);
      }
    });
    final signedIn =
        ref.watch(authControllerProvider.select((a) => a.isAuthenticated));
    if (!signedIn && s.step != DeletionStep.done) {
      return AppScaffold(
        appBar: const AppTopBar(title: Ar.deleteAccount),
        body: Center(
            child: PrimaryButton(Ar.signIn,
                expand: false, onPressed: () => context.push('/login'))),
      );
    }
    return switch (s.step) {
      DeletionStep.intro => _intro(s),
      DeletionStep.codeSent => _code6(s),
      DeletionStep.done => _done(s),
    };
  }

  Widget _intro(DeletionState s) {
    final ctrl = ref.read(deletionControllerProvider.notifier);
    return AppScaffold(
      appBar: const AppTopBar(title: Ar.deleteAccount),
      body: FormScroll(children: [
        const Text(Ar.deleteAccountTitle, style: WexText.titleL),
        const SizedBox(height: 12),
        const Text(Ar.deleteIntroLead, style: WexText.body),
        const SizedBox(height: 12),
        for (final t in const [
          Ar.deletePoint1,
          Ar.deletePoint2,
          Ar.deletePoint3
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Icon(LucideIcons.circleCheck,
                    size: 18, color: context.wex.muted),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(t, style: WexText.body)),
            ]),
          ),
        const SizedBox(height: 16),
        PrimaryButton(Ar.deleteSendCode,
            icon: LucideIcons.mail,
            loading: s.busy,
            onPressed: s.busy ? null : () => unawaited(ctrl.sendCode())),
        if (_google) ...[
          const SizedBox(height: 12),
          SecondaryButton(Ar.deleteWithGoogle,
              onPressed:
                  s.busy ? null : () => unawaited(ctrl.confirmWithGoogle())),
        ],
      ]),
    );
  }

  Widget _code6(DeletionState s) {
    final ctrl = ref.read(deletionControllerProvider.notifier);
    final fieldError = s.error?.fieldError('code');
    return AppScaffold(
      appBar: const AppTopBar(title: Ar.deleteAccount),
      bottomBar: PrimaryButton(Ar.deleteConfirm,
          loading: s.busy, onPressed: s.busy ? null : _confirmCode),
      body: FormScroll(children: [
        const SizedBox(height: 12),
        Text(Ar.deleteCodeSent(_email),
            textAlign: TextAlign.center, style: context.wex.bodyS),
        const SizedBox(height: 24),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _code,
            focusNode: _codeFocus,
            autofocus: true,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: deletionCodeLength,
            scrollPadding: fieldScrollPadding(context),
            style: WexText.titleL.copyWith(letterSpacing: 10),
            inputFormatters: [
              TextInputFormatter.withFunction((old, v) {
                final d =
                    toAsciiDigits(v.text).replaceAll(RegExp(r'[^0-9]'), '');
                final cut = d.length > deletionCodeLength
                    ? d.substring(0, deletionCodeLength)
                    : d;
                return TextEditingValue(
                    text: cut,
                    selection: TextSelection.collapsed(offset: cut.length));
              }),
            ],
            onSubmitted: (_) => _confirmCode(),
            decoration: InputDecoration(
                counterText: '', hintText: '------', errorText: fieldError),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
              onPressed: s.busy ? null : () => unawaited(ctrl.sendCode()),
              child: const Text(Ar.deleteResend)),
        ),
      ]),
    );
  }

  Widget _done(DeletionState s) {
    final at = s.result?.scheduledAt;
    return AppScaffold(
      appBar: const AppTopBar(title: Ar.deleteAccount, showBack: false),
      body: FormScroll(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(LucideIcons.circleCheck, size: 48, color: context.wex.success),
          const SizedBox(height: 16),
          const Text(Ar.deleteRequested,
              textAlign: TextAlign.center, style: WexText.titleL),
          const SizedBox(height: 8),
          Text(
              at == null
                  ? Ar.deleteScheduledSoon
                  : Ar.deleteScheduledOn(formatDateAr(at)),
              textAlign: TextAlign.center,
              style: WexText.body),
          const SizedBox(height: 8),
          Text(Ar.deleteUndoHint,
              textAlign: TextAlign.center, style: context.wex.bodyS),
          const SizedBox(height: 24),
          PrimaryButton(Ar.deleteBackToStore,
              expand: false, onPressed: () => context.go('/')),
        ],
      ),
    );
  }
}
