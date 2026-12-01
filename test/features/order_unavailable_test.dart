import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/features/orders/presentation/order_detail_screen.dart';
import 'package:wex_app/l10n/tr.dart';

import '../support/harness.dart';

void main() {
  for (final (name, f) in [
    ('403', const ForbiddenFailure('', statusCode: 403) as Failure),
    ('404', const NotFoundFailure('', statusCode: 404) as Failure),
  ]) {
    testWidgets('order $name from a notification: short friendly message',
        (t) async {
      await pumpScreen(
        t,
        const OrderDetailScreen(orderNumber: 'WEX-251201-AB12C'),
        overrides: [
          orderDetailProvider('WEX-251201-AB12C')
              .overrideWith((ref) async => throw ApiException(f)),
        ],
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(tr('notify.orderUnavailable')), findsOneWidget);
      // Not the generic error page: no retry button, no reference chip.
      expect(find.text('تعذّر تحميل الطلب.'), findsNothing);
      expect(find.textContaining('رقم المرجع'), findsNothing);
    });
  }

  testWidgets('a network failure keeps the retry state', (t) async {
    await pumpScreen(
      t,
      const OrderDetailScreen(orderNumber: 'WEX-251201-AB12C'),
      overrides: [
        orderDetailProvider('WEX-251201-AB12C').overrideWith(
            (ref) async => throw const ApiException(NetworkFailure())),
      ],
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(tr('notify.orderUnavailable')), findsNothing);
    expect(find.text('تعذّر تحميل الطلب.'), findsOneWidget);
  });
}
