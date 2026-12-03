import 'package:flutter/material.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../l10n/tr.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../domain/proof_upload.dart';

/// Under the upload button: "preparing", a percent bar while sending, and after a failure the
/// reason, receipt.failed (the photo is kept; retry or WhatsApp), "أعد المحاولة" (same photo,
/// same key) and the WhatsApp option.
class UploadStatus extends StatelessWidget {
  final ProofUploadState state;
  final VoidCallback onRetry;

  /// Send the receipt through WhatsApp instead; null hides the option (no shop number yet).
  final VoidCallback? onWhatsApp;
  const UploadStatus(
      {super.key, required this.state, required this.onRetry, this.onWhatsApp});

  @override
  Widget build(BuildContext context) {
    switch (state.stage) {
      case ProofStage.preparing:
        return _line(context, Ar.uploadPreparing, null);
      case ProofStage.uploading:
        return _line(context, Ar.uploadProgress(state.percent),
            state.percent == 0 ? null : state.percent / 100);
      case ProofStage.failed:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
              key: const Key('upload-failed'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.failure?.message ?? '', style: WexText.body),
                const SizedBox(height: 4),
                Text(tr('receipt.failed'),
                    key: const Key('receipt-failed'), style: context.wex.bodyS),
                const SizedBox(height: 12),
                SecondaryButton(Ar.uploadRetry,
                    icon: LucideIcons.refreshCw, onPressed: onRetry),
                if (onWhatsApp != null) ...[
                  const SizedBox(height: 8),
                  SecondaryButton(tr('net.whatsapp'),
                      key: const Key('upload-whatsapp'),
                      icon: LucideIcons.messageCircle,
                      onPressed: onWhatsApp),
                ],
              ]),
        );
      case ProofStage.idle:
      case ProofStage.done:
        return const SizedBox.shrink();
    }
  }

  Widget _line(BuildContext context, String text, double? value) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
            key: const Key('upload-progress'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: context.wex.bodyS),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: value, color: context.wex.primary, minHeight: 4),
            ]),
      );
}
