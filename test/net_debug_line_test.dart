import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/env.dart';
import 'package:wex_app/core/network/net_diagnostics.dart';
import 'package:wex_app/features/app_gate/app_banner_slot.dart';

import 'support/shell_harness.dart';

void main() {
  testWidgets('flag on: path + status line; no query, no token', (t) async {
    await pumpShell(t, AppTab.account, api: Api.serverError, extra: [
      showNetDebugProvider.overrideWithValue(true),
    ]);
    final c = ProviderScope.containerOf(t.element(find.byType(AppBannerSlot)));
    c.read(netDiagnosticsProvider.notifier).record(NetEvent(
        NetEvent.sanitizePath('/orders?token=SECRET&e=a@b.c'),
        status: 503));
    await t.pump();
    final line = find.byKey(const Key('net-debug-line'));
    expect(line, findsOneWidget);
    final text = (t.widget(line) as Text).data!;
    expect(text, '/orders  503');
    expect(text, isNot(contains('SECRET')));
    expect(text, isNot(contains('@')));
  });

  testWidgets('flag off: no line even with a failure recorded', (t) async {
    await pumpShell(t, AppTab.account, api: Api.serverError, extra: [
      showNetDebugProvider.overrideWithValue(false),
    ]);
    final c = ProviderScope.containerOf(t.element(find.byType(AppBannerSlot)));
    c
        .read(netDiagnosticsProvider.notifier)
        .record(const NetEvent('/orders', status: 503));
    await t.pump();
    expect(find.byKey(const Key('net-debug-line')), findsNothing);
  });

  test('default build has the flag off', () {
    expect(Env.showAuthDebug, isFalse);
  });

  test('2xx on the same path clears, on another path keeps', () {
    final d = NetDiagnostics()..record(const NetEvent('/a', status: 500));
    d.record(const NetEvent('/b', status: 200));
    expect(d.state, isNotNull);
    d.record(const NetEvent('/a', status: 200));
    expect(d.state, isNull);
  });

  group('NetEvent.sanitizePath', () {
    test('drops query and fragment', () {
      expect(
          NetEvent.sanitizePath('/orders?token=abc&email=a@b.c#x'), '/orders');
    });
    test('masks emails and long opaque segments', () {
      expect(NetEvent.sanitizePath('/auth/a@b.com/x'), '/auth/:x/x');
      expect(NetEvent.sanitizePath('/r/${'a' * 40}'), '/r/:x');
    });
    test('keeps ordinary paths', () {
      expect(NetEvent.sanitizePath('/products/hp-probook-440'),
          '/products/hp-probook-440');
    });
  });
}
