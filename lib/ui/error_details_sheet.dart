import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/network/request_meta.dart';
import '../core/strings.dart';
import '../core/utils/launchers.dart';
import 'app_sheet.dart';
import 'app_toast.dart';
import 'buttons.dart';
import 'icons.dart';

/// Khartoum time (UTC+2, no DST) as `YYYY-MM-DD HH:mm`, Western digits.
String khartoumStamp(DateTime now) {
  final k = now.toUtc().add(const Duration(hours: 2));
  String p(int n) => n.toString().padLeft(2, '0');
  return '${k.year.toString().padLeft(4, '0')}-${p(k.month)}-${p(k.day)} ${p(k.hour)}:${p(k.minute)}';
}

/// The four support lines and nothing else: reference, app version, platform, time.
String supportMessageFor(String reference, {DateTime? now, bool? ios}) =>
    Ar.supportMessage(
        ref: reference,
        version: appVersionHeader(),
        platform: platformHeader(ios: ios) == 'ios'
            ? Ar.platformIos
            : Ar.platformAndroid,
        time: khartoumStamp(now ?? DateTime.now()));

/// The only place a request id is shown: a toast stays one short sentence, "التفاصيل" opens this.
/// The id is copyable and can be sent to support on WhatsApp ([whatsapp] empty: no WhatsApp button).
Future<void> showErrorDetails(BuildContext context, String reference,
        {String whatsapp = '',
        DateTime? now,
        Future<void> Function(String number, {String? text}) open =
            openWhatsApp}) =>
    showAppSheet<void>(
      context,
      title: Ar.errSheetTitle,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(Ar.errSheetHint, style: WexText.body),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                    color: ctx.wex.surface2,
                    borderRadius: BorderRadius.circular(10)),
                child: SelectableText(reference,
                    key: const Key('error-reference'),
                    textDirection: TextDirection.ltr,
                    style: WexText.body),
              ),
              const SizedBox(height: 16),
              SecondaryButton(Ar.copyNumber, icon: LucideIcons.copy,
                  onPressed: () {
                Clipboard.setData(ClipboardData(text: reference));
                AppToast.info(ctx, Ar.referenceCopied);
              }),
              if (whatsapp.isNotEmpty) ...[
                const SizedBox(height: 8),
                PrimaryButton(Ar.sendSupport,
                    icon: LucideIcons.messageCircle,
                    onPressed: () => open(whatsapp,
                        text: supportMessageFor(reference, now: now))),
              ],
            ]),
      ),
    );
