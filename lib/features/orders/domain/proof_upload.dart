import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/api_exception.dart';
import '../../checkout/domain/idempotency_attempt.dart';

/// Receipt photo weight: longest side, JPEG quality and size target (slow mobile networks).
abstract final class ProofImagePolicy {
  static const maxSide = 1600;
  static const quality = 80;
  static const targetBytes = 600 * 1024;

  /// Quality is lowered in steps while the file is still over [targetBytes], never below this.
  static const floorQuality = 50;
  static const qualityStep = 10;
}

/// Writes a JPEG of [src] to [dst] no larger than [maxSide] on its longest side at [quality];
/// returns the written path, or null when the image could not be re-encoded.
typedef CompressFile = Future<String?> Function(String src, String dst,
    {required int maxSide, required int quality});
typedef FileLength = Future<int> Function(String path);

Future<String?> _nativeCompress(String src, String dst,
    {required int maxSide, required int quality}) async {
  final out = await FlutterImageCompress.compressAndGetFile(src, dst,
      quality: quality,
      minWidth: maxSide,
      minHeight: maxSide,
      format: CompressFormat.jpeg);
  return out?.path;
}

Future<int> _nativeLength(String path) => File(path).length();

/// The file to upload: [src] re-encoded to the policy, quality stepping down until it is under
/// the target. Falls back to the original when compression is unavailable.
Future<String> prepareProofImage(String src,
    {CompressFile compress = _nativeCompress,
    FileLength length = _nativeLength}) async {
  var q = ProofImagePolicy.quality;
  String? best;
  while (true) {
    final out = await compress(src, '${src}_c.jpg',
        maxSide: ProofImagePolicy.maxSide, quality: q);
    if (out == null) return best ?? src;
    best = out;
    if (await length(out) <= ProofImagePolicy.targetBytes) return out;
    if (q - ProofImagePolicy.qualityStep < ProofImagePolicy.floorQuality) {
      return out;
    }
    q -= ProofImagePolicy.qualityStep;
  }
}

enum ProofStage { idle, preparing, uploading, failed, done }

class ProofUploadState {
  final ProofStage stage;

  /// 0..100 while uploading.
  final int percent;

  /// The prepared photo, kept after a failure so "retry" re-sends it without asking again.
  final String? filePath;
  final Failure? failure;
  const ProofUploadState(this.stage,
      {this.percent = 0, this.filePath, this.failure});

  bool get busy =>
      stage == ProofStage.preparing || stage == ProofStage.uploading;
}

typedef ProofSender = Future<void> Function(String number, String path,
    {required String idempotencyKey, ProgressCallback? onProgress});

/// Receipt upload for one order: prepare the photo, send it with progress, and on failure keep
/// the file and the Idempotency-Key so [retry] re-sends the very same request.
class ProofUploadController extends StateNotifier<ProofUploadState> {
  final String orderNumber;
  final ProofSender _send;
  final Future<String> Function(String) _prepare;
  final IdempotencyAttempt _attempt;

  ProofUploadController(this.orderNumber, this._send,
      {Future<String> Function(String)? prepare, IdempotencyAttempt? attempt})
      : _prepare = prepare ?? prepareProofImage,
        _attempt = attempt ?? IdempotencyAttempt(),
        super(const ProofUploadState(ProofStage.idle));

  /// A newly picked photo: one user action, one key.
  Future<bool> start(String pickedPath) async {
    _attempt.reset();
    state = const ProofUploadState(ProofStage.preparing);
    final String file;
    try {
      file = await _prepare(pickedPath);
    } catch (_) {
      // Compression is an optimisation: send the original.
      return _upload(pickedPath);
    }
    return _upload(file);
  }

  /// Re-send the kept photo with the same key.
  Future<bool> retry() {
    final f = state.filePath;
    if (f == null || state.busy) return Future.value(false);
    return _upload(f);
  }

  Future<bool> _upload(String file) async {
    final key = _attempt.begin(file);
    if (key == null) {
      state = ProofUploadState(ProofStage.failed,
          filePath: file,
          failure: const IdempotencyKeyReusedFailure('', statusCode: 409));
      return false;
    }
    state = ProofUploadState(ProofStage.uploading, filePath: file);
    try {
      await _send(orderNumber, file, idempotencyKey: key,
          onProgress: (sent, total) {
        if (total <= 0 || !mounted) return;
        final p = (sent * 100 ~/ total).clamp(0, 100);
        if (p != state.percent) {
          state = ProofUploadState(ProofStage.uploading,
              percent: p, filePath: file);
        }
      });
    } on ApiException catch (e) {
      _attempt.failed(e.failure);
      if (mounted) {
        state = ProofUploadState(ProofStage.failed,
            filePath: file, failure: e.failure);
      }
      return false;
    }
    _attempt.succeeded();
    if (mounted) state = const ProofUploadState(ProofStage.done);
    return true;
  }
}

/// One controller per order page; it dies with the page (the photo stays on the device).
final proofUploadProvider = StateNotifierProvider.autoDispose
    .family<ProofUploadController, ProofUploadState, String>((ref, number) {
  final repo = ref.read(orderRepositoryProvider);
  return ProofUploadController(
      number,
      (n, path, {required idempotencyKey, onProgress}) => repo.uploadProof(
          n, path,
          idempotencyKey: idempotencyKey, onProgress: onProgress));
});
