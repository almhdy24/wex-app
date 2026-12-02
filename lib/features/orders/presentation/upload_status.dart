import 'package:flutter/material.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../domain/proof_upload.dart';

/// Under the upload button: "preparing", a percent bar while sending, and after a failure the
/// reason, a note that the photo is kept, and "أعد المحاولة" (same photo, same key).
class UploadStatus extends StatelessWidget {
  final ProofUploadState state;
  final VoidCallback onRetry;
  const UploadStatus({super.key, required this.state, required this.onRetry});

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
                Text(Ar.uploadKept, style: context.wex.bodyS),
                const SizedBox(height: 12),
                SecondaryButton(Ar.uploadRetry,
                    icon: LucideIcons.refreshCw, onPressed: onRetry),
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
