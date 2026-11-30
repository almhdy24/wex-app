import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/typography.dart';
import '../../ui/app_sheet.dart';
import '../../ui/buttons.dart';
import '../../ui/icons.dart';

/// Our own explanation, shown BEFORE the Android 13 system dialog.
/// Called after the first order and from the notification settings; asks the system only on "تفعيل".
Future<bool> explainAndRequestPush(BuildContext context, WidgetRef ref) async {
  final svc = ref.read(pushServiceProvider);
  final ok = await showAppSheet<bool>(
    context,
    title: 'تفعيل الإشعارات',
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Point(LucideIcons.package, 'تحديثات طلبك فور حدوثها'),
            const _Point(LucideIcons.clock, 'تذكير قبل انتهاء تثبيت السعر'),
            const _Point(LucideIcons.tag, 'العروض، ويمكنك إيقافها وحدها'),
            const SizedBox(height: 16),
            PrimaryButton('تفعيل الإشعارات',
                onPressed: () => Navigator.of(ctx).pop(true)),
            const SizedBox(height: 8),
            SecondaryButton('ليس الآن',
                onPressed: () => Navigator.of(ctx).pop(false)),
          ]),
    ),
  );
  if (ok == true) return svc.requestPermission();
  await svc.markAsked();
  return false;
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Point(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(icon, size: 20, color: context.wex.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: WexText.body)),
        ]),
      );
}
