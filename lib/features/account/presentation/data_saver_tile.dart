import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/network/data_saver.dart';
import '../../../core/strings.dart';

/// Account switch: smaller images and no prefetch, kept on the device.
class DataSaverTile extends ConsumerWidget {
  const DataSaverTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      key: const Key('data-saver-switch'),
      contentPadding: EdgeInsets.zero,
      title: Text(Ar.dataSaver,
          style: WexText.body.copyWith(fontWeight: FontWeight.w500)),
      subtitle: Text(Ar.dataSaverHint, style: context.wex.bodyS),
      value: ref.watch(dataSaverProvider),
      activeThumbColor: context.wex.primary,
      onChanged: (v) => ref.read(dataSaverProvider.notifier).set(v),
    );
  }
}
