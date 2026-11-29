import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/design/colors.g.dart';
import '../../core/design/typography.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/app_top_bar.dart';
import '../../ui/buttons.dart';
import '../../ui/icons.dart';
import '../../ui/states.dart';
import '../push/push_permission.dart';

class PushPreferencesScreen extends ConsumerWidget {
  const PushPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(centerPrefsProvider);
    final repo = ref.read(notificationRepositoryProvider);
    Future<void> toggle(String key, bool v) async {
      try {
        await repo.updateCenterPrefs({key: v});
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('تعذّر حفظ الإعداد. حاول مجددًا.')));
        }
      }
      ref.invalidate(centerPrefsProvider);
    }

    return AppScaffold(
      appBar: const AppTopBar(title: 'إعدادات الإشعارات'),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            ErrorState(onRetry: () => ref.invalidate(centerPrefsProvider)),
        data: (p) => ListView(
          padding: AppScaffold.listPadding(context, top: 4),
          children: [
            _row(
                'تحديثات الطلبات والدفع',
                'تأكيد الطلب، التجهيز، الاستلام والتوصيل',
                p.orderUpdates,
                (v) => toggle('order_updates', v)),
            _row('تذكير تثبيت السعر', 'قبل انتهاء مهلة تثبيت السعر',
                p.priceLock, (v) => toggle('price_lock', v)),
            _row('العروض والإعلانات', 'عروض المتجر وإشعارات الأسعار', p.promos,
                (v) => toggle('promos', v)),
            const SizedBox(height: 16),
            SecondaryButton('السماح بإشعارات الجهاز', icon: LucideIcons.bell,
                onPressed: () async {
              final granted = await explainAndRequestPush(context, ref);
              if (context.mounted && !granted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('فعّل الإشعارات لاحقًا من إعدادات الجهاز')));
              }
            }),
            const SizedBox(height: 8),
            SecondaryButton('إرسال إشعار تجريبي', icon: LucideIcons.send,
                onPressed: () async {
              await ref.read(pushRepositoryProvider).sendTest();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم إرسال إشعار تجريبي')));
              }
            }),
          ],
        ),
      ),
    );
  }

  Widget _row(
          String label, String sub, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label,
            style: WexText.body.copyWith(fontWeight: FontWeight.w500)),
        subtitle: Text(sub, style: WexText.bodyS),
        value: value,
        activeThumbColor: WexColors.navy600,
        onChanged: onChanged,
      );
}
