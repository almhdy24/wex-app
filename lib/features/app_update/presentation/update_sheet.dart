import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/palette.dart';
import '../../../core/strings.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/buttons.dart';
import '../domain/update_policy.dart';
import 'update_controller.dart';

/// The optional-update sheet: 'تحديث جديد متاح', a short body, "حدّث الآن" / "لاحقًا".
/// "لاحقًا" snoozes for three days; closing the sheet any other way only counts as shown.
Future<void> showUpdateSheet(
    BuildContext context, WidgetRef ref, UpdateDecision decision) {
  final controller = ref.read(updateControllerProvider.notifier);
  return showAppSheet<void>(
    context,
    title: Ar.updateSheetTitle,
    builder: (ctx) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              decision.kind == UpdateKind.strong
                  ? Ar.updateSheetBodyStrong
                  : Ar.updateSheetBody,
              key: const Key('update-sheet-body'),
              style: context.wex.bodyS.copyWith(fontSize: 15)),
          const SizedBox(height: 20),
          PrimaryButton(Ar.updateNow, onPressed: () async {
            Navigator.of(ctx).pop();
            final ok = await controller.accept(decision);
            if (!ok && context.mounted) {
              AppToast.error(context, Ar.updateFailed);
            }
          }),
          const SizedBox(height: 8),
          SecondaryButton(Ar.notNow, onPressed: () {
            unawaited(controller.snooze());
            Navigator.of(ctx).pop();
          }),
        ],
      ),
    ),
  );
}
