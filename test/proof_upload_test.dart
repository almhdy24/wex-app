import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/swr_cache.dart';
import 'package:wex_app/data/repositories/order_repository.dart';
import 'package:wex_app/features/orders/domain/proof_upload.dart';
import 'package:wex_app/features/orders/presentation/upload_status.dart';
import 'package:wex_app/l10n/tr.dart';

import 'support/harness.dart';

typedef _Call = ({String number, String path, String key});

class _FakeUploader {
  final calls = <_Call>[];
  final List<Failure?> script; // null = succeed
  _FakeUploader(this.script);

  Future<void> call(String number, String path,
      {required String idempotencyKey, ProgressCallback? onProgress}) async {
    calls.add((number: number, path: path, key: idempotencyKey));
    onProgress?.call(50, 100);
    onProgress?.call(100, 100);
    final f = script.length >= calls.length ? script[calls.length - 1] : null;
    if (f != null) throw ApiException(f);
  }
}

ProofUploadController _ctl(_FakeUploader u) =>
    ProofUploadController('WEX-1', u.call,
        prepare: (p) async => '$p.small.jpg');

void main() {
  group('compression policy', () {
    test('1600 px longest side, JPEG quality 80, 600 KB target', () {
      expect(ProofImagePolicy.maxSide, 1600);
      expect(ProofImagePolicy.quality, 80);
      expect(ProofImagePolicy.targetBytes, 600 * 1024);
    });

    test('first pass uses 1600 / 80 and stops when under the target', () async {
      final seen = <({int side, int q})>[];
      final out = await prepareProofImage('/p/a.jpg',
          compress: (s, d, {required maxSide, required quality}) async {
            seen.add((side: maxSide, q: quality));
            return d;
          },
          length: (_) async => 300 * 1024);
      expect(seen, [(side: 1600, q: 80)]);
      expect(out, '/p/a.jpg_c.jpg');
    });

    test('over 600 KB: quality steps down 80, 70, 60 until it fits', () async {
      final qs = <int>[];
      final sizes = [900, 700, 500];
      final out = await prepareProofImage('/p/a.jpg',
          compress: (s, d, {required maxSide, required quality}) async {
            qs.add(quality);
            return d;
          },
          length: (_) async => sizes[qs.length - 1] * 1024);
      expect(qs, [80, 70, 60]);
      expect(out, isNotEmpty);
    });

    test('never below quality 50, even when still too big', () async {
      final qs = <int>[];
      await prepareProofImage('/p/a.jpg',
          compress: (s, d, {required maxSide, required quality}) async {
            qs.add(quality);
            return d;
          },
          length: (_) async => 5 * 1024 * 1024);
      expect(qs, [80, 70, 60, 50]);
    });

    test('an image that cannot be re-encoded is sent as picked', () async {
      final out = await prepareProofImage('/p/a.jpg',
          compress: (s, d, {required maxSide, required quality}) async => null,
          length: (_) async => 1);
      expect(out, '/p/a.jpg');
    });
  });

  group('upload controller', () {
    test('reports percent while sending, then done', () async {
      final u = _FakeUploader([null]);
      final c = _ctl(u);
      final seen = <int>[];
      c.addListener((s) {
        if (s.stage == ProofStage.uploading) seen.add(s.percent);
      });
      expect(await c.start('/p/a.jpg'), isTrue);
      expect(seen, containsAllInOrder([0, 50, 100]));
      expect(c.state.stage, ProofStage.done);
      expect(u.calls.single.path, '/p/a.jpg.small.jpg',
          reason: 'the compressed copy is what travels');
    });

    test('a network failure keeps the file; retry re-sends with the SAME key',
        () async {
      final u = _FakeUploader([const NetworkFailure(), null]);
      final c = _ctl(u);
      expect(await c.start('/p/a.jpg'), isFalse);
      expect(c.state.stage, ProofStage.failed);
      expect(c.state.filePath, '/p/a.jpg.small.jpg');
      expect(c.state.failure, isA<NetworkFailure>());

      expect(await c.retry(), isTrue);
      expect(u.calls.length, 2);
      expect(u.calls[1].key, u.calls[0].key);
      expect(u.calls[1].path, u.calls[0].path, reason: 'not compressed again');
      expect(c.state.stage, ProofStage.done);
    });

    test('a timeout and a 503 both keep the key', () async {
      final u = _FakeUploader([
        const TimeoutFailure(),
        const ServerFailure('', statusCode: 503),
        null
      ]);
      final c = _ctl(u);
      await c.start('/p/a.jpg');
      await c.retry();
      await c.retry();
      expect(u.calls.map((c) => c.key).toSet().length, 1);
    });

    test('a new photo is a new action with a new key', () async {
      final u = _FakeUploader([null, null]);
      final c = _ctl(u);
      await c.start('/p/a.jpg');
      await c.start('/p/b.jpg');
      expect(u.calls[0].key, isNot(u.calls[1].key));
    });

    test('a definitive 422 drops the key (nothing was stored)', () async {
      final u = _FakeUploader([
        const ValidationFailure('x', statusCode: 422),
        null,
      ]);
      final c = _ctl(u);
      await c.start('/p/a.jpg');
      await c.retry();
      expect(u.calls[1].key, isNot(u.calls[0].key));
    });

    test('retry does nothing while a send is running or nothing failed',
        () async {
      final c = _ctl(_FakeUploader([null]));
      expect(await c.retry(), isFalse);
    });
  });

  group('repository', () {
    test('uploadProof sends the Idempotency-Key and reports progress',
        () async {
      final dir = await Directory.systemTemp.createTemp('proof');
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/p.jpg')..writeAsBytesSync([1, 2, 3, 4]);
      final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(
          200, {'success': true, 'message': '', 'data': {}}));
      final api = ApiClient(
          dio: Dio(BaseOptions(
              baseUrl: 'https://example.test/api/v1',
              validateStatus: (_) => true))
            ..httpClientAdapter = a,
          cache: SwrCache());
      await OrderRepository(api)
          .uploadProof('WEX-1', f.path, idempotencyKey: 'wex-key-12345');
      expect(a.requests.single.path, endsWith('/orders/WEX-1/payment-proof'));
      expect(a.requests.single.headers['Idempotency-Key'], 'wex-key-12345');
      expect(a.requests.single.data, isA<FormData>());
    });
  });

  group('status under the button', () {
    testWidgets('percent while sending, retry button after a failure',
        (t) async {
      var retries = 0;
      Widget host(ProofUploadState s) =>
          Scaffold(body: UploadStatus(state: s, onRetry: () => retries++));
      await pumpScreen(
          t, host(const ProofUploadState(ProofStage.uploading, percent: 42)));
      expect(find.text('جارٍ رفع الصورة 42%'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await pumpScreen(
          t,
          host(const ProofUploadState(ProofStage.failed,
              filePath: '/p/a.jpg', failure: NetworkFailure())));
      expect(find.text('أعد المحاولة'), findsOneWidget);
      expect(find.text(tr('receipt.failed')), findsOneWidget);
      expect(find.byKey(const Key('upload-whatsapp')), findsNothing,
          reason: 'no WhatsApp option without a shop number');
      await t.tap(find.text('أعد المحاولة'));
      expect(retries, 1);
    });

    testWidgets('receipt.failed offers WhatsApp when the number is known',
        (t) async {
      var wa = 0;
      await pumpScreen(
          t,
          Scaffold(
              body: UploadStatus(
                  state: const ProofUploadState(ProofStage.failed,
                      filePath: '/p/a.jpg', failure: TimeoutFailure()),
                  onRetry: () {},
                  onWhatsApp: () => wa++)));
      await t.tap(find.byKey(const Key('upload-whatsapp')));
      expect(wa, 1);
      expect(find.text(tr('net.whatsapp')), findsOneWidget);
    });
  });
}
