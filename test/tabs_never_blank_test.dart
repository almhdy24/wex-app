import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/design/palette.dart';
import 'package:wex_app/core/network/connectivity_service.dart';

import 'support/shell_harness.dart';

void main() {
  for (final tab in AppTab.values) {
    group('${tab.name} tab', () {
      testWidgets('loading: skeleton or content', (t) async {
        await pumpShell(t, tab, api: Api.never, signedIn: true);
        expectNotBlank(t, tab);
        // Past 6 s the slow banner joins; the tab still shows its skeleton.
        await t.pump(const Duration(seconds: 7));
        expectNotBlank(t, tab);
      });
      testWidgets(
          'server error (500): an error state, not the no-internet banner',
          (t) async {
        await pumpShell(t, tab, api: Api.serverError, signedIn: true);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
        expect(find.textContaining('الشبكة متصلة لكن الإنترنت لا يعمل'),
            findsNothing);
      });
      testWidgets('empty list: an empty state', (t) async {
        await pumpShell(t, tab, api: Api.emptyOk, signedIn: true);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
      });
      testWidgets('offline with the banner showing', (t) async {
        await pumpShell(t, tab,
            api: Api.offline, signedIn: true, net: NetStatus.offline);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
      });
      testWidgets('limited with the banner showing', (t) async {
        await pumpShell(t, tab,
            api: Api.offline, signedIn: true, net: NetStatus.limited);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
        expect(find.textContaining('الشبكة متصلة لكن الإنترنت لا يعمل'),
            findsOneWidget);
      });
      testWidgets('offline banner over cached/served content keeps the content',
          (t) async {
        await pumpShell(t, tab,
            api: Api.goodThenOffline, signedIn: true, net: NetStatus.offline);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
        final expected = switch (tab) {
          AppTab.home || AppTab.store => find.textContaining('ProBook'),
          AppTab.orders => find.text('لا توجد طلبات بعد'),
          AppTab.account => find.text('حسابي'),
        };
        expect(expected, findsWidgets);
        expect(find.textContaining('لا يوجد اتصال بالشبكة'), findsOneWidget);
      });
      testWidgets('guest, dark theme: content visible and readable', (t) async {
        await pumpShell(t, tab,
            api: Api.offline,
            brightness: Brightness.dark,
            net: NetStatus.limited);
        await t.pump(const Duration(seconds: 2));
        expectNotBlank(t, tab);
        expect(lowContrastTexts(t, tab, WexPalette.dark), isEmpty);
      });
    });
  }
}
