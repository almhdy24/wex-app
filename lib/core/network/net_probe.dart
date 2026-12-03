import 'dart:async';
import 'dart:io' show NetworkInterface;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../app/env.dart';
import 'net_config.dart';

/// One probe round: did it succeed, and how long did the (first) success take.
@immutable
class ProbeResult {
  final bool ok;
  final Duration rtt;
  const ProbeResult(this.ok, this.rtt);
  const ProbeResult.failed([this.rtt = Duration.zero]) : ok = false;

  @override
  String toString() =>
      'ProbeResult(${ok ? 'ok' : 'failed'}, ${rtt.inMilliseconds}ms)';
}

/// Is the user's own internet working? Independent of our servers.
typedef IndependentProbe = Future<ProbeResult> Function(NetConfig config);

/// Is OUR server healthy? GET /health, nothing else decides this.
typedef HealthProbe = Future<ProbeResult> Function(NetConfig config);

/// True when some non-loopback network interface is up (no lookup, no traffic). A hint only.
typedef InterfacePresence = Future<bool> Function();

/// Interfaces other than loopback with an address. Errors count as "present": the probes decide.
Future<bool> defaultInterfacePresence() async {
  try {
    final all = await NetworkInterface.list(includeLoopback: false);
    return all.any((i) => i.addresses.isNotEmpty);
  } catch (_) {
    return true;
  }
}

/// A bare Dio: no interceptors, no auth, none of our headers. Any HTTP status is returned, never
/// thrown, so the caller decides what counts as success.
Dio bareDio({String baseUrl = '', required Duration timeout}) =>
    Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: timeout,
      sendTimeout: timeout,
      receiveTimeout: timeout,
      validateStatus: (_) => true,
      headers: <String, Object?>{},
    ));

/// GETs every probe URL at once; the first 2xx answer wins (its RTT is the result). Fails only
/// when every URL failed or [NetConfig.probeTimeout] passed. Uses its own bare client.
IndependentProbe independentProbe({Dio? dio, DateTime Function()? now}) {
  final clock = now ?? DateTime.now;
  return (cfg) async {
    final client = dio ?? bareDio(timeout: cfg.probeTimeout);
    final start = clock();
    final done = Completer<ProbeResult>();
    final cancel = CancelToken();
    var pending = cfg.probes.length;
    void fail() {
      if (--pending == 0 && !done.isCompleted) {
        done.complete(ProbeResult.failed(clock().difference(start)));
      }
    }

    for (final url in cfg.probes) {
      unawaited(() async {
        try {
          final r = await client
              .get<Object?>(url, cancelToken: cancel)
              .timeout(cfg.probeTimeout);
          final s = r.statusCode ?? 0;
          if (s >= 200 && s < 300) {
            if (!done.isCompleted) {
              done.complete(ProbeResult(true, clock().difference(start)));
            }
          } else {
            fail();
          }
        } catch (_) {
          fail();
        }
      }());
    }
    final result = await done.future.timeout(cfg.probeTimeout,
        onTimeout: () => ProbeResult.failed(cfg.probeTimeout));
    cancel.cancel('probe done');
    return result;
  };
}

/// GET /health on our API: 204 is healthy; any other answer, an error or [NetConfig.healthTimeout]
/// is a failure. No credentials, no interceptors.
HealthProbe healthProbe({Dio? dio, DateTime Function()? now}) {
  final clock = now ?? DateTime.now;
  return (cfg) async {
    final client =
        dio ?? bareDio(baseUrl: Env.apiBase, timeout: cfg.healthTimeout);
    final start = clock();
    final cancel = CancelToken();
    try {
      final r = await client
          .get<Object?>('/health', cancelToken: cancel)
          .timeout(cfg.healthTimeout);
      return ProbeResult(r.statusCode == 204, clock().difference(start));
    } catch (_) {
      cancel.cancel('health timeout');
      return ProbeResult.failed(clock().difference(start));
    }
  };
}
