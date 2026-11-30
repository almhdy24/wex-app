import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/states.dart';
import '../../push/push_permission.dart';

class PushPreferencesScreen extends ConsumerWidget {
  const PushPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(centerPrefsProvider);
    final repo = ref.read(notificationRepositoryProvider);
    Future<void> toggle(String key, bool v) async {
      try {
        await repo.updateCenterPrefs({key: v});
      } on ApiException catch (e) {
        if (context.mounted) {
          AppToast.failure(context, e.failure, onRetry: () => toggle(key, v));
        }
      }
      ref.invalidate(centerPrefsProvider);
    }

    return AppScaffold(
      appBar: const AppTopBar(title: 'إعدادات الإشعارات'),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            error: e, onRetry: () => ref.invalidate(centerPrefsProvider)),
        data: (p) => ListView(
          padding: AppScaffold.listPadding(context, top: 4),
          children: [
            _row(
                context,
                'تحديثات الطلبات والدفع',
                'تأكيد الطلب، التجهيز، الاستلام والتوصيل',
                p.orderUpdates,
                (v) => toggle('order_updates', v)),
            _row(context, 'تذكير تثبيت السعر', 'قبل انتهاء مهلة تثبيت السعر',
                p.priceLock, (v) => toggle('price_lock', v)),
            _row(context, 'العروض والإعلانات', 'عروض المتجر وإشعارات الأسعار',
                p.promos, (v) => toggle('promos', v)),
            const SizedBox(height: 16),
            SecondaryButton('السماح بإشعارات الجهاز', icon: LucideIcons.bell,
                onPressed: () async {
              final granted = await explainAndRequestPush(context, ref);
              if (context.mounted && !granted) {
                AppToast.info(
                    context, 'فعّل الإشعارات لاحقًا من إعدادات الجهاز');
              }
            }),
            const SizedBox(height: 8),
            SecondaryButton('إرسال إشعار تجريبي', icon: LucideIcons.send,
                onPressed: () async {
              try {
                await ref.read(pushRepositoryProvider).sendTest();
                if (context.mounted) AppToast.success(context, Ar.testSent);
              } on ApiException catch (e) {
                if (context.mounted) AppToast.failure(context, e.failure);
              }
            }),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String sub, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label,
            style: WexText.body.copyWith(fontWeight: FontWeight.w500)),
        subtitle: Text(sub, style: context.wex.bodyS),
        value: value,
        activeThumbColor: context.wex.primary,
        onChanged: onChanged,
      );
}
