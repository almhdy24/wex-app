import '../../../app/env.dart';
import '../../../l10n/tr.dart';

/// Public product page (the store's own URL pattern; the app also opens it as an App Link).
String productShareUrl(String slug, {String origin = Env.origin}) =>
    '$origin/products/${Uri.encodeComponent(slug)}';

/// Text handed to the system share sheet: the name, then the link on its own line.
String productShareText(String name, String slug,
        {String origin = Env.origin}) =>
    '$name\n${productShareUrl(slug, origin: origin)}';

/// Order page link for order summaries.
String orderShareUrl(String orderNumber, {String origin = Env.origin}) =>
    '$origin/orders/${Uri.encodeComponent(orderNumber)}';

/// WhatsApp message to the shop about a device: the greeting with the name, then the link on its own line.
String productInquiryText(String name, String slug,
        {String origin = Env.origin}) =>
    '${tr('product.askMessage', {
          'name': name
        })}\n${productShareUrl(slug, origin: origin)}';
