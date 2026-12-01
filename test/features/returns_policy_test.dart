import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/strings.dart';
import 'package:wex_app/data/models/order.dart';
import 'package:wex_app/features/orders/presentation/order_detail_screen.dart';
import 'package:wex_app/l10n/strings.g.dart';

import '../support/harness.dart';

/// The one returns policy (owner decision): no returns after receipt; the customer inspects the
/// device at pickup or delivery; a clear technical defect not stated on the device page gets a
/// full, immediate refund by transfer to the paying account.
void main() {
  final returnWords =
      RegExp('إرجاع|ارجاع|استرجاع|استرداد|استبدال|تبديل|مرتجع|يُرد');
  final period =
      RegExp(r'\d+\s*(يوم|أيام|يومًا|أسبوع|ساعة)|خلال\s+(\d+|يوم|أيام|أسبوع)');

  test('every shared string that mentions returns or refunds states the policy',
      () {
    final hits =
        kStrings.entries.where((e) => returnWords.hasMatch(e.value)).toList();
    expect(hits.map((e) => e.key),
        containsAll(['product.returnNote', 'policy.returnWindow']));
    final returnsOnly = RegExp('إرجاع|ارجاع|استرجاع|استبدال|تبديل|مرتجع');
    for (final e in hits) {
      expect(period.hasMatch(e.value), isFalse,
          reason: '${e.key} names a period');
      if (!returnsOnly.hasMatch(e.value)) continue; // refund method wording
      expect(e.value, contains('بعد الاستلام'),
          reason: '${e.key} must say nothing is accepted after receipt');
      expect(
          RegExp('(^|\\s)لا\\s+(يُقبل\\s+)?(الإرجاع|إرجاع)|ولا إرجاع|لا يوجد إرجاع')
              .hasMatch(e.value),
          isTrue,
          reason: '${e.key} must exclude returns after receipt');
    }
  });

  test(
      'inspection at receipt is part of the how-to and the refund method is by transfer',
      () {
    expect(Ar.howTo4, contains('عاين'));
    expect(Ar.returnNote, contains('عند الاستلام'));
    expect(Ar.returnWindow, contains('يعاين العميل الجهاز عند الاستلام'));
    expect(Ar.refundMethod, contains('بالتحويل إلى الحساب'));
  });

  test('the account policy label does not promise returns', () {
    expect(Ar.returns, isNot(contains('الإرجاع')));
  });

  testWidgets('order details show the returns policy and the refund method',
      (t) async {
    t.view.physicalSize = const Size(360, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final o = OrderDetail.fromJson({
      'order_number': 'WEX-20261101-0001',
      'status': 'confirmed',
      'status_label': 'تم التأكيد',
      'delivery_type': 'pickup',
      'subtotal_sdg': 1000,
      'discount_sdg': 0,
      'total_sdg': 1000,
      'items': [
        {'product_name': 'HP 440', 'quantity': 1, 'line_total_sdg': 1000}
      ],
    });
    await pumpScreen(
      t,
      const OrderDetailScreen(orderNumber: 'WEX-20261101-0001'),
      overrides: [
        orderDetailProvider('WEX-20261101-0001').overrideWith((ref) async => o),
      ],
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    expect(find.text(Ar.returns, skipOffstage: false), findsOneWidget);
    expect(find.text(Ar.returnWindow, skipOffstage: false), findsOneWidget);
    expect(find.text(Ar.refundMethod, skipOffstage: false), findsOneWidget);
  });
}
