import '../../../app/env.dart';
import '../../../core/format/money.dart';
import '../../../core/strings.dart';
import '../../../data/models/order.dart';
import '../../product/domain/product_share.dart';
import 'order_timeline.dart';

/// Plain-text order summary for the share sheet: what the customer already knows plus the order
/// link. No bank account, phone or address.
String orderSummaryText(OrderDetail o, {String origin = Env.origin}) => [
      Ar.shareOrderHeading,
      '${Ar.orderNumberLabel}: ${isolate(o.orderNumber)}',
      '${Ar.orderStatusLabel}: ${o.statusLabel.isEmpty ? orderStatusLabel(o.status) : o.statusLabel}',
      for (final i in o.items) '- ${i.name} × ${i.quantity}',
      if (o.couponCode != null && o.couponDiscountSdg > 0)
        '${Ar.couponLine(o.couponCode!)}: ${formatMoney(-o.couponDiscountSdg)}',
      '${Ar.total}: ${formatMoney(o.totalSdg)}',
      orderShareUrl(o.orderNumber, origin: origin),
    ].join('\n');
