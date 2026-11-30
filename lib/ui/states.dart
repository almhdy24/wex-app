import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/errors/failure.dart';
import '../core/network/api_exception.dart';
import '../core/strings.dart';
import 'app_toast.dart';
import 'buttons.dart';
import 'icons.dart';

/// 48px line icon + two lines of text + one action. No illustrations.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Optional widget under the action (e.g. a copyable reference id).
  final Widget? extra;
  const EmptyState(
      {super.key,
      this.icon = LucideIcons.packageOpen,
      required this.title,
      this.body,
      this.actionLabel,
      this.onAction,
      this.extra});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        // Scrolls instead of overflowing on short viewports (keyboard up, large text).
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: box.hasBoundedHeight ? box.maxHeight : 0),
            child: Center(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(icon, size: 48, color: context.wex.muted),
                      const SizedBox(height: 16),
                      Text(title,
                          textAlign: TextAlign.center, style: WexText.titleM),
                      if (body != null) ...[
                        const SizedBox(height: 4),
                        Text(body!,
                            textAlign: TextAlign.center,
                            style: context.wex.bodyS),
                      ],
                      if (actionLabel != null) ...[
                        const SizedBox(height: 24),
                        PrimaryButton(actionLabel!,
                            onPressed: onAction, expand: false),
                      ],
                      if (extra != null) ...[const SizedBox(height: 8), extra!],
                    ]),
              ),
            ),
          ),
        ),
      );
}

/// Failed load with Retry. Pass the caught [error] so the copy matches the failure (offline,
/// timeout, server...) and, when there is one, a copyable reference id is shown.
class ErrorState extends StatelessWidget {
  final String? message;
  final Object? error;
  final VoidCallback onRetry;
  const ErrorState(
      {super.key, this.message, this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final f = error == null ? null : failureOf(error!);
    final title = message ?? f?.message ?? Ar.loadErrorFull;
    final detail = (message != null && f != null && f is! UnknownFailure)
        ? f.message
        : null;
    return EmptyState(
      icon: f is NetworkFailure ? LucideIcons.wifiOff : LucideIcons.circleAlert,
      title: title,
      body: detail,
      actionLabel: Ar.retry,
      onAction: onRetry,
      extra: f?.reference == null ? null : _ReferenceChip(f!.reference!),
    );
  }
}

class _ReferenceChip extends StatelessWidget {
  final String reference;
  const _ReferenceChip(this.reference);
  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: () {
          Clipboard.setData(ClipboardData(text: reference));
          AppToast.info(context, Ar.referenceCopied);
        },
        icon: const Icon(LucideIcons.copy, size: 16),
        label: Text(referenceLine(reference), style: context.wex.label),
      );
}

/// Section-level failure: one line and a retry action inside the section. Secondary or
/// background loads use this instead of a toast, so a failed rail never interrupts the screen.
class InlineRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const InlineRetry({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Icon(LucideIcons.circleAlert, size: 20, color: context.wex.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: context.wex.bodyS)),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onRetry,
            child: const Text(Ar.retry),
          ),
        ]),
      );
}
