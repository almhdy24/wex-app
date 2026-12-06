import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show HttpClientAdapter;
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter/foundation.dart';

/// Connecting in the style of Happy Eyeballs (RFC 8305).
///
/// Why: a Wi-Fi network can hand out an IPv6 address and route that never answers. A client that
/// tries the resolved addresses one after another waits out the first (dead) IPv6 address before it
/// ever tries IPv4, so every request (and our own connectivity probes) fails on that Wi-Fi while
/// Chrome, which races both families, works. Here the families are raced with a short stagger,
/// each attempt gets its own short timeout, and the first socket that connects wins.
///
/// TLS: `HttpClient.connectionFactory` must return an already secured socket for https (it does NOT
/// add TLS itself; a plain socket sends clear HTTP to port 443 and Cloudflare answers 400). The race
/// runs on plain TCP sockets and the winner is then upgraded with [SecureSocket.secure] using the
/// URL's host, so the server name (SNI), certificate check and Host header stay those of the URL.

/// One connection attempt: its eventual result and a way to abandon it.
class ConnectAttempt<T> {
  final Future<T> result;
  final void Function() cancel;
  const ConnectAttempt(this.result, this.cancel);
}

typedef HostResolver = Future<List<InternetAddress>> Function(
    String host, InternetAddressType type);
typedef AddressConnector<T> = ConnectAttempt<T> Function(
    InternetAddress address, int port);

Future<List<InternetAddress>> systemResolve(
        String host, InternetAddressType type) =>
    InternetAddress.lookup(host, type: type);

/// Wraps a connected plain socket in TLS for [host] (default certificate validation).
typedef TlsUpgrade = Future<Socket> Function(Socket socket, String host);
Future<Socket> secureUpgrade(Socket socket, String host) =>
    SecureSocket.secure(socket, host: host);

ConnectAttempt<Socket> socketConnect(InternetAddress a, int port) {
  final task = Socket.startConnect(a, port);
  return ConnectAttempt(task.then((t) => t.socket),
      () => unawaited(task.then((t) => t.cancel(), onError: (_) {})));
}

String _family(InternetAddress a) =>
    a.type == InternetAddressType.IPv6 ? 'v6' : 'v4';

/// What happened while connecting, for the closed-testing diagnostics line only. Holds families,
/// outcomes and durations: never an address, a URL, a header or a body.
@immutable
class ConnectTrace {
  /// `system` (any family) or `v4-only` / `v6-only` when the first lookup had to be redone.
  final String resolver;
  final int v4;
  final int v6;
  final Duration resolveTime;

  /// `v6 timeout 4000ms`, `v4 ok 130ms`, ... in the order the attempts ended.
  final List<String> attempts;
  final Duration total;

  /// Exception type that ended the whole connect (null on success).
  final String? error;
  const ConnectTrace({
    required this.resolver,
    required this.v4,
    required this.v6,
    required this.resolveTime,
    required this.attempts,
    required this.total,
    this.error,
  });

  String get line {
    final dns = 'dns $resolver v4:$v4 v6:$v6 ${resolveTime.inMilliseconds}ms';
    final tail = error == null ? 'ok' : error!;
    return '$dns | ${attempts.join(', ')} | $tail ${total.inMilliseconds}ms';
  }

  @override
  String toString() => line;
}

/// Resolves [host] (a second lookup with another strategy when the first fails), then races the
/// addresses: first the family the system lists first, the other family after [stagger], then
/// alternating, each with its own [attemptTimeout]. A failed attempt starts the next one at once.
/// The first success wins and the rest are cancelled; when every attempt failed a
/// [SocketException] is thrown.
Future<T> happyConnect<T>(
  String host,
  int port, {
  HostResolver resolver = systemResolve,
  required AddressConnector<T> connector,
  Duration stagger = const Duration(milliseconds: 250),
  Duration attemptTimeout = const Duration(seconds: 4),
  Duration resolveTimeout = const Duration(seconds: 4),
  void Function(ConnectTrace)? onTrace,
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final t0 = clock();
  Duration since(DateTime t) => clock().difference(t);

  // ---- resolution: the system's answer first, then one more attempt with another strategy.
  var strategy = 'system';
  List<InternetAddress> addrs = const [];
  Object? resolveError;
  final r0 = clock();
  Future<List<InternetAddress>> tryLookup(InternetAddressType t) async {
    try {
      return await resolver(host, t).timeout(resolveTimeout);
    } catch (e) {
      resolveError = e;
      return const [];
    }
  }

  addrs = await tryLookup(InternetAddressType.any);
  if (addrs.isEmpty) {
    // A router that drops AAAA answers can fail or stall a dual-stack lookup while the plain A
    // lookup still works: ask for one family at a time.
    strategy = 'v4-only';
    addrs = await tryLookup(InternetAddressType.IPv4);
    if (addrs.isEmpty) {
      strategy = 'v6-only';
      addrs = await tryLookup(InternetAddressType.IPv6);
    }
  }
  final resolveTime = since(r0);
  final v4s = [
    for (final a in addrs)
      if (a.type != InternetAddressType.IPv6) a
  ];
  final v6s = [
    for (final a in addrs)
      if (a.type == InternetAddressType.IPv6) a
  ];
  final attemptsLog = <String>[];
  void trace(Object? error) => onTrace?.call(ConnectTrace(
        resolver: strategy,
        v4: v4s.length,
        v6: v6s.length,
        resolveTime: resolveTime,
        attempts: List.unmodifiable(attemptsLog),
        total: since(t0),
        error: error?.runtimeType.toString(),
      ));

  if (addrs.isEmpty) {
    final e =
        SocketException('Host lookup failed (${resolveError.runtimeType})');
    trace(e);
    throw e;
  }

  // Interleave, starting with the family the system listed first.
  final firstIsV6 = addrs.first.type == InternetAddressType.IPv6;
  final a = firstIsV6 ? v6s : v4s, b = firstIsV6 ? v4s : v6s;
  final order = <InternetAddress>[];
  for (var i = 0; i < a.length || i < b.length; i++) {
    if (i < a.length) order.add(a[i]);
    if (i < b.length) order.add(b[i]);
  }

  final done = Completer<T>();
  final live = <int, ConnectAttempt<T>>{};
  final timers = <Timer>[];
  var next = 0, failed = 0;
  Timer? staggerTimer;

  void finish(T value) {
    if (done.isCompleted) return;
    for (final k in live.keys.toList()) {
      live.remove(k)?.cancel();
    }
    staggerTimer?.cancel();
    for (final t in timers) {
      t.cancel();
    }
    trace(null);
    done.complete(value);
  }

  void startNext() {
    staggerTimer?.cancel();
    if (done.isCompleted || next >= order.length) return;
    final idx = next++;
    final addr = order[idx];
    final started = clock();
    ConnectAttempt<T> attempt;
    try {
      attempt = connector(addr, port);
    } catch (e) {
      attemptsLog.add('${_family(addr)} ${e.runtimeType} 0ms');
      failed++;
      if (failed == order.length && !done.isCompleted) {
        const err = SocketException('Connection failed on every address');
        trace(err);
        done.completeError(err);
      } else {
        startNext();
      }
      return;
    }
    live[idx] = attempt;
    var ended = false;
    void fail(String why) {
      if (ended || done.isCompleted) return;
      ended = true;
      live.remove(idx)?.cancel();
      attemptsLog
          .add('${_family(addr)} $why ${since(started).inMilliseconds}ms');
      failed++;
      if (failed >= order.length) {
        const err = SocketException('Connection failed on every address');
        trace(err);
        done.completeError(err);
      } else {
        startNext();
      }
    }

    final timeout = Timer(attemptTimeout, () => fail('timeout'));
    timers.add(timeout);
    attempt.result.then((v) {
      timeout.cancel();
      if (ended) return;
      ended = true;
      attemptsLog.add('${_family(addr)} ok ${since(started).inMilliseconds}ms');
      if (done.isCompleted) {
        attempt.cancel();
      } else {
        live.remove(idx);
        finish(v);
      }
    }, onError: (Object e) {
      timeout.cancel();
      fail(e.runtimeType.toString());
    });
    if (next < order.length) staggerTimer = Timer(stagger, startNext);
  }

  startNext();
  return done.future;
}

/// `HttpClient.connectionFactory` that connects with [happyConnect]. [onTrace] receives each
/// connect's trace (set only in closed-testing builds).
Future<ConnectionTask<Socket>> Function(Uri, String?, int?)
    happyConnectionFactory({
  HostResolver resolver = systemResolve,
  void Function(ConnectTrace)? onTrace,
  Duration stagger = const Duration(milliseconds: 250),
  Duration attemptTimeout = const Duration(seconds: 4),
  TlsUpgrade tls = secureUpgrade,
}) {
  return (Uri url, String? proxyHost, int? proxyPort) async {
    final host = proxyHost ?? url.host;
    // https without a proxy: the winning socket gets TLS for the URL's host before HttpClient uses it
    final secure = proxyHost == null && url.isScheme('https');
    final port = proxyPort ??
        (url.hasPort ? url.port : (url.scheme == 'https' ? 443 : 80));
    final socket = Completer<Socket>();
    var cancelled = false;
    unawaited(happyConnect<Socket>(
      host,
      port,
      resolver: resolver,
      stagger: stagger,
      attemptTimeout: attemptTimeout,
      onTrace: onTrace,
      connector: socketConnect,
    ).then((s) async => secure ? await tls(s, url.host) : s).then((s) {
      if (cancelled || socket.isCompleted) {
        s.destroy();
      } else {
        socket.complete(s);
      }
    }, onError: (Object e, StackTrace st) {
      if (!socket.isCompleted) socket.completeError(e, st);
    }));
    return ConnectionTask.fromSocket(socket.future, () {
      cancelled = true;
      if (!socket.isCompleted) {
        socket.completeError(const SocketException('Connection cancelled'));
      }
    });
  };
}

/// Closed-testing hook: the latest connect trace (see `Env.showAuthDebug`).
void Function(ConnectTrace)? connectTraceSink;

/// The adapter every Wex Dio uses: Happy-Eyeballs connecting, everything else default.
class WexHttpAdapter extends IOHttpClientAdapter {
  WexHttpAdapter()
      : super(
          createHttpClient: () => HttpClient()
            ..connectionFactory = happyConnectionFactory(
                onTrace: (t) => connectTraceSink?.call(t)),
        );
}

HttpClientAdapter wexHttpAdapter() => WexHttpAdapter();

/// Process-wide: every `HttpClient` (images through cached_network_image included) connects with
/// [happyConnectionFactory]. Installed once in `main`.
class WexHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory =
            happyConnectionFactory(onTrace: (t) => connectTraceSink?.call(t));
}
