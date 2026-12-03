import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/auth/auth_repository.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/request_meta.dart';
import 'package:wex_app/ui/error_details_sheet.dart';

import 'support/harness.dart';

final _hex32 = RegExp(r'^[0-9a-f]{32}$');

ApiClient _client(ScriptedAdapter a) => ApiClient(
        dio: Dio(BaseOptions(
            baseUrl: 'https://example.test/api/v1',
            headers: {'X-Client': 'native'},
            validateStatus: (_) => true))
          ..httpClientAdapter = a,
        jitter: 0,
        retryBackoff: const [
          Duration(milliseconds: 1),
          Duration(milliseconds: 1),
          Duration(milliseconds: 1),
        ]);

String _id(RequestOptions o) => o.headers['X-Request-Id'] as String;
DioException _down(RequestOptions o) =>
    DioException(requestOptions: o, type: DioExceptionType.connectionError);
Map<String, Object?> _err(int s, String id) => {
      'success': false,
      'message': 'x',
      'error': {'code': 'FORBIDDEN', 'message': 'ممنوع', 'request_id': id},
    };

void main() {
  test('newRequestId: 32 lowercase hex, never repeats', () {
    final ids = {for (var i = 0; i < 500; i++) newRequestId()};
    expect(ids.length, 500);
    expect(ids.every(_hex32.hasMatch), isTrue);
  });

  test('version header: build appended, fallback, max 20 chars', () {
    expect(appVersionHeader(version: '1.3.0', build: '59'), '1.3.0+59');
    expect(appVersionHeader(version: '1.3.0', build: ''), '1.3.0');
    expect(appVersionHeader(version: '1.3.0', build: '9' * 30).length, 20);
    expect(platformHeader(ios: true), 'ios');
    expect(platformHeader(ios: false), 'android');
  });

  test('GET and POST carry id, version, platform and X-Client', () async {
    final a = ScriptedAdapter((o, n) async =>
        ScriptedAdapter.json(200, {'success': true, 'data': {}}));
    final c = _client(a);
    await c.get('/ping');
    await c.post('/x', body: {'a': 1});
    expect(a.requests.length, 2);
    for (final o in a.requests) {
      expect(_id(o), matches(_hex32));
      expect(o.headers['X-App-Version'], appVersionHeader());
      expect(o.headers['X-Platform'], Platform.isIOS ? 'ios' : 'android');
      expect(o.headers['X-Client'], 'native');
    }
    expect(_id(a.requests[0]), isNot(_id(a.requests[1])));
  });

  test('multipart upload carries the headers too', () async {
    final a = ScriptedAdapter((o, n) async =>
        ScriptedAdapter.json(200, {'success': true, 'data': {}}));
    await _client(a).post('/orders/1/payment-proof',
        body: FormData.fromMap({'a': 'b'}),
        options: Options(headers: {'Idempotency-Key': 'k'}));
    expect(_id(a.requests.single), matches(_hex32));
    expect(a.requests.single.headers['X-Platform'], isNotNull);
  });

  test(
      'every retry attempt gets a new id; the final failure shows the LAST one',
      () async {
    final a = ScriptedAdapter((o, n) async => throw _down(o));
    ApiException? err;
    try {
      await _client(a).get('/orders');
    } on ApiException catch (e) {
      err = e;
    }
    expect(a.requests.length, 4);
    final ids = a.requests.map(_id).toList();
    expect(ids.toSet().length, 4);
    expect(err!.failure, isA<NetworkFailure>());
    expect(err.failure.reference ?? err.failure.requestId, ids.last);
  });

  test('transport failure (no retry, POST) reports the id that was sent',
      () async {
    final a = ScriptedAdapter((o, n) async => throw _down(o));
    try {
      await _client(a).post('/orders', body: {});
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.failure.requestId, _id(a.requests.single));
    }
  });

  test('timeout failure carries the sent id', () async {
    final a = ScriptedAdapter((o, n) async => throw DioException(
        requestOptions: o, type: DioExceptionType.receiveTimeout));
    try {
      await _client(a).post('/orders', body: {});
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.failure, isA<TimeoutFailure>());
      expect(e.failure.requestId, _id(a.requests.single));
    }
  });

  test(
      '4xx and 5xx: reference equals the id sent (= the one the server echoes)',
      () async {
    for (final s in [403, 500]) {
      final a = ScriptedAdapter(
          (o, n) async => ScriptedAdapter.json(s, _err(s, _id(o)), headers: {
                'x-request-id': [_id(o)]
              }));
      try {
        await _client(a).post('/orders', body: {});
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.failure.requestId, _id(a.requests.single));
        expect(e.failure.statusCode, s);
      }
    }
  });

  test('a different server id loses to ours; no id sent falls back to server',
      () {
    final f = failureFromResponse(403, _err(403, 'serverid'),
        sentRequestId: 'a' * 32);
    expect(f.requestId, 'a' * 32);
    final g = failureFromResponse(403, _err(403, 'serverid'));
    expect(g.requestId, 'serverid');
  });

  test('Google sign-in API failure shows the id sent for POST /auth/google',
      () async {
    final a = ScriptedAdapter(
        (o, n) async => ScriptedAdapter.json(403, _err(403, _id(o))));
    try {
      await AuthRepository(_client(a)).googleSignIn('tok');
      fail('should throw');
    } on ApiException catch (e) {
      expect(a.requests.single.path, '/auth/google');
      expect(
          e.failure.reference ?? e.failure.requestId, _id(a.requests.single));
    }
  });

  group('details sheet', () {
    const id = 'abcdef0123456789abcdef0123456789';
    final at = DateTime.utc(2026, 12, 2, 22, 5); // Khartoum: 2026-12-03 00:05

    Future<BuildContext> pump(WidgetTester t) async {
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(
          theme: buildWexTheme(),
          home: Scaffold(body: Builder(builder: (c) {
            ctx = c;
            return const SizedBox();
          }))));
      return ctx;
    }

    testWidgets('shows the id, copies it, sends exactly four lines', (t) async {
      String? sentTo, sentText;
      final ctx = await pump(t);
      String? clip;
      t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clip = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      unawaited(showErrorDetails(ctx, id, whatsapp: '0912345678', now: at,
          open: (n, {text}) async {
        sentTo = n;
        sentText = text;
      }));
      await t.pumpAndSettle();
      expect(find.text(id), findsOneWidget);
      await t.tap(find.text('انسخ الرقم'));
      await t.pump();
      expect(clip, id);
      await t.tap(find.text('أرسل إلى الدعم'));
      await t.pump();
      expect(sentTo, '0912345678');
      // What wa.me receives, decoded.
      final decoded = Uri.decodeComponent(Uri.encodeComponent(sentText!));
      final lines = decoded.split('\n');
      expect(lines, [
        'الرقم المرجعي: $id',
        'إصدار التطبيق: ${appVersionHeader()}',
        'المنصة: ${Platform.isIOS ? 'آيفون' : 'أندرويد'}',
        'الوقت: 2026-12-03 00:05',
      ]);
      expect(decoded, isNot(contains('@')));
      expect(RegExp(r'\d{9,}').hasMatch(decoded.replaceAll(id, '')), isFalse);
    });

    testWidgets('no support button without a shop number', (t) async {
      final ctx = await pump(t);
      unawaited(showErrorDetails(ctx, id));
      await t.pumpAndSettle();
      expect(find.text('أرسل إلى الدعم'), findsNothing);
      expect(find.text('انسخ الرقم'), findsOneWidget);
    });
  });
}
