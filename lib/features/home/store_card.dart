import 'package:flutter/material.dart';

import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/design/typography.dart';
import '../../core/format/store_status.dart';
import '../../core/utils/launchers.dart';
import '../../data/models/shop.dart';
import '../../l10n/tr.dart';
import '../../ui/buttons.dart';
import '../../ui/icons.dart';
import '../../ui/tag.dart';

/// Store card on the home screen: address, hours, open/closed status, one request line and the
/// call / WhatsApp / map buttons. Every value comes from the shop settings (`/shop` + `/app-config`);
/// a value the owner has not set hides its row or button, never a placeholder. This card holds the
/// only WhatsApp entry of the home screen.
class StoreCard extends StatelessWidget {
  final Shop shop;
  const StoreCard({super.key, required this.shop});

  @override
  Widget build(BuildContext context) {
    final hours = shop.storeHours;
    final status =
        hours == null ? null : storeStatus(DateTime.now().toUtc(), hours);
    final hasMap = shop.address.isNotEmpty || shop.shopMapLink.isNotEmpty;
    final buttons = <Widget>[
      if (shop.phone.isNotEmpty)
        SecondaryButton(tr('home.store.call'),
            icon: LucideIcons.phone,
            compact: true,
            onPressed: () => openDialer(shop.phone)),
      if (shop.whatsapp.isNotEmpty)
        SecondaryButton(tr('home.store.whatsapp'),
            icon: LucideIcons.messageCircle,
            compact: true,
            onPressed: () => openWhatsApp(shop.whatsapp)),
      if (hasMap)
        SecondaryButton(tr('home.store.map'),
            icon: LucideIcons.map,
            compact: true,
            onPressed: () => shop.shopMapLink.isNotEmpty
                ? openUrl(shop.shopMapLink)
                : openMaps(shop.address)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('home.store.title'), style: WexText.titleM),
          if (shop.address.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.mapPin, size: 20, color: context.wex.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(shop.address, style: WexText.body)),
            ]),
          ],
          if (shop.workingHours.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.clock, size: 20, color: context.wex.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(shop.workingHours, style: WexText.body)),
            ]),
          ],
          if (status != null) ...[
            const SizedBox(height: 12),
            AppTag(status.text,
                kind: status.isOpen ? TagKind.success : TagKind.neutral),
          ],
          // The former "request a device" card, as one line above the buttons (needs WhatsApp).
          if (shop.whatsapp.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(tr('home.store.request'), style: WexText.body),
          ],
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(children: [
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: buttons[i]),
              ],
            ]),
          ],
        ]),
      ),
    );
  }
}
