import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/strings.dart';
import '../core/utils/launchers.dart';
import 'app_sheet.dart';
import 'app_toast.dart';
import 'buttons.dart';
import 'icons.dart';

/// The only place a request id is shown: a toast stays one short sentence, "التفاصيل" opens this.
/// The id is copyable and can be sent to support on WhatsApp ([whatsapp] empty: no WhatsApp button).
Future<void> showErrorDetails(BuildContext context, String reference,
        {String whatsapp = ''}) =>
    showAppSheet<void>(
      context,
      title: Ar.errSheetTitle,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(Ar.errSheetHint, style: WexText.body),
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
                PrimaryButton(Ar.sendWhatsapp,
                    icon: LucideIcons.messageCircle,
                    onPressed: () =>
                        openWhatsApp(whatsapp, text: Ar.waErrorRef(reference))),
              ],
            ]),
      ),
    );
