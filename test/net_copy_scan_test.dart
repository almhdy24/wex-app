import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// rg-proof: no old network keys or messages survive in lib/.
void main() {
  final files = [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          !f.path.endsWith('strings.g.dart'))
        f,
  ];
  // Code only: comment lines may talk about SnackBars and the like.
  String read(File f) => f
      .readAsLinesSync()
      .where((l) => !l.trimLeft().startsWith('//'))
      .join('\n');

  test('no old network keys or message strings in lib', () {
    final bad = <Pattern>[
      RegExp(r"net\.offline\b"),
      RegExp(r"net\.limited\b"),
      RegExp(r"net\.slow(?![_A-Za-z])"),
      RegExp(r"net\.serverBusy"),
      RegExp(r"net\.lastUpdated"),
      'لا يوجد اتصال',
      'لا توجد اتصال',
      'الخادم مشغول',
      RegExp('no internet', caseSensitive: false),
      RegExp(r'netOffline|netLimited|netSlow\b|netServerBusy|offlineRetry'),
      RegExp(r'ConnectivityService|NetStatus|apiHealthProbe'),
    ];
    final hits = <String>[];
    for (final f in files) {
      final s = read(f);
      for (final p in bad) {
        if (s.contains(p)) hits.add('${f.path}: $p');
      }
    }
    expect(hits, isEmpty);
  });

  test('network message keys are used only by the net line and its wiring', () {
    final user = RegExp(
        r"""['"]net\.(slow_network|slow_server|no_internet|device_offline|server_down|host_unreachable|back_online|retry|viewSaved|whatsapp|age)['"]""");
    final allowed = {
      'lib/features/app_gate/net_line.dart',
      'lib/core/strings.dart', // net.age (age of saved data)
      'lib/features/orders/presentation/upload_status.dart', // net.whatsapp
      'lib/l10n/strings.g.dart',
    };
    final users = {
      for (final f in files)
        if (user.hasMatch(read(f))) f.path,
    };
    expect(users.difference(allowed), isEmpty);
  });

  test('no SnackBar or ScaffoldMessenger for network state', () {
    for (final f in files) {
      final s = read(f);
      expect(s.contains('SnackBar'), isFalse, reason: f.path);
      expect(s.contains('ScaffoldMessenger'), isFalse, reason: f.path);
    }
  });

  test('the only places that say order.verifying / receipt.failed', () {
    String who(String k) => [
          for (final f in files)
            if (read(f).contains("'$k'") && !f.path.endsWith('strings.g.dart'))
              f.path
        ].join(',');
    expect(who('order.verifying'),
        'lib/features/checkout/presentation/checkout_screen.dart');
    expect(who('receipt.failed'),
        'lib/features/orders/presentation/upload_status.dart');
  });
}
