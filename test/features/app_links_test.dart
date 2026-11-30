import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wex_app/app/router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('router has the routes the App Links point at', () {
    final paths = <String>[];
    void walk(List<RouteBase> routes) {
      for (final r in routes) {
        if (r is GoRoute) paths.add(r.path);
        walk(r.routes);
      }
    }

    walk(appRouter.configuration.routes);
    expect(
        paths, containsAll(['/products/:slug', '/p/:slug', '/orders/:number']));
  });

  test(
      'manifest declares a verified https filter for every path the router serves',
      () {
    final xml =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(xml, contains('android:autoVerify="true"'));
    expect(xml, contains('android:scheme="https"'));
    expect(xml, contains('android:host="wex-technology.com"'));
    for (final p in ['/products/', '/p/', '/orders/']) {
      expect(xml, contains('android:pathPrefix="$p"'));
    }
    expect(xml, contains('flutter_deeplinking_enabled'));
  });

  test('assetlinks doc keeps the fingerprint a placeholder', () {
    final doc = File('docs/APP-LINKS.md').readAsStringSync();
    expect(doc, contains('<SIGNING_CERT_SHA256_PLACEHOLDER>'));
    expect(RegExp(r'([0-9A-F]{2}:){31}[0-9A-F]{2}').hasMatch(doc), isFalse);
  });
}
