import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../core/design/palette.dart';
import '../../../core/strings.dart';
import '../../../ui/app_toast.dart';
import '../domain/update_policy.dart';
import 'update_controller.dart';
import 'update_sheet.dart';

/// Account screen footer: 'ويكس تكنولوجي · الإصدار X' with 'التحقق من التحديثات' under it.
/// A tap runs a visible check: up to date (toast), update available (the update sheet), or
/// not a Play install (opens the store page).
class VersionCheckTile extends ConsumerStatefulWidget {
  const VersionCheckTile({super.key});
  @override
  ConsumerState<VersionCheckTile> createState() => _State();
}

class _State extends ConsumerState<VersionCheckTile> {
  bool _busy = false;

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = await ref.read(updateControllerProvider.notifier).checkNow();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r.outcome) {
      case ManualCheck.upToDate:
        AppToast.success(context, Ar.updateUpToDate);
      case ManualCheck.failed:
        AppToast.error(context, Ar.updateFailed);
      case ManualCheck.storeOpened:
        break;
      case ManualCheck.offer:
        final d = r.decision;
        if (d != null && d.kind != UpdateKind.none) {
          await showUpdateSheet(context, ref, d);
        }
    }
  }

  @override
  Widget build(BuildContext context) => Center(
        child: InkWell(
          key: const Key('version-check'),
          onTap: () => unawaited(_check()),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 4),
              Text(Ar.versionLine(Env.appVersion), style: context.wex.label),
              Text(_busy ? Ar.updateChecking : Ar.updateCheck,
                  style: context.wex.label.copyWith(
                      color: context.wex.primary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
            ]),
          ),
        ),
      );
}
