import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/data/models/shop.dart';
import 'package:wex_app/features/home/store_card.dart';
import 'package:wex_app/ui/icons.dart';

import '../support/harness.dart';

Shop _shop(
        {String address = 'مول أمدرمان، الشهداء',
        String phone = '0912345678',
        String whatsapp = '249912345678',
        String hours = 'السبت - الخميس: 9 ص - 9 م',
        String map = ''}) =>
    Shop(
        name: 'wex',
        address: address,
        phone: phone,
        whatsapp: whatsapp,
        workingHours: hours,
        shopMapLink: map,
        lockHours: 4,
        appDiscountPercent: 0,
        ordersEnabled: true,
        ordersDisabledMessage: '',
        tickerEnabled: false);

Future<void> _pump(WidgetTester t, Shop shop) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pumpScreen(t, Scaffold(body: StoreCard(shop: shop)), overrides: [
    authControllerProvider.overrideWith((ref) => FakeAuth()),
    keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
  ]);
}

const _request = 'لم تجد جهازك؟ اطلبه عبر واتساب.';

void main() {
  testWidgets('full settings: three buttons, call reads exactly "اتصل"',
      (t) async {
    await _pump(t, _shop());
    expect(find.text('اتصل'), findsOneWidget);
    expect(find.textContaining('اتصل '), findsNothing);
    expect(find.text('واتساب'), findsOneWidget);
    expect(find.text('الخريطة'), findsOneWidget);
    expect(find.text('مول أمدرمان، الشهداء'), findsOneWidget);
    expect(find.text('السبت - الخميس: 9 ص - 9 م'), findsOneWidget);
  });

  testWidgets('the request line is ONE line above the buttons', (t) async {
    await _pump(t, _shop());
    final line = find.text(_request);
    expect(line, findsOneWidget);
    expect(t.getSize(line).height, lessThanOrEqualTo(24));
    expect(t.getRect(line).bottom,
        lessThanOrEqualTo(t.getRect(find.text('واتساب')).top));
    expect(find.text('لم تجد الجهاز الذي تريده؟'), findsNothing);
  });

  testWidgets('WhatsApp appears once in the card', (t) async {
    await _pump(t, _shop());
    expect(find.byIcon(LucideIcons.messageCircle), findsOneWidget);
  });

  testWidgets('no phone: no call button, no placeholder', (t) async {
    await _pump(t, _shop(phone: ''));
    expect(find.text('اتصل'), findsNothing);
    expect(find.byIcon(LucideIcons.phone), findsNothing);
    expect(find.text('واتساب'), findsOneWidget);
  });

  testWidgets('no WhatsApp: no button and no request line', (t) async {
    await _pump(t, _shop(whatsapp: ''));
    expect(find.text('واتساب'), findsNothing);
    expect(find.byIcon(LucideIcons.messageCircle), findsNothing);
    expect(find.text(_request), findsNothing);
  });

  testWidgets('no address and no map link: no map button, no address row',
      (t) async {
    await _pump(t, _shop(address: ''));
    expect(find.text('الخريطة'), findsNothing);
    expect(find.byIcon(LucideIcons.mapPin), findsNothing);
  });

  testWidgets('a map link alone keeps the map button', (t) async {
    await _pump(t, _shop(address: '', map: 'https://maps.example/x'));
    expect(find.text('الخريطة'), findsOneWidget);
  });

  testWidgets('no hours: no hours row', (t) async {
    await _pump(t, _shop(hours: ''));
    expect(find.byIcon(LucideIcons.clock), findsNothing);
  });

  testWidgets('nothing set: only the title, no buttons, no exception',
      (t) async {
    await _pump(t, _shop(address: '', phone: '', whatsapp: '', hours: ''));
    expect(find.text('المتجر'), findsOneWidget);
    expect(find.text('اتصل'), findsNothing);
    expect(find.text('الخريطة'), findsNothing);
  });
}
