import 'dart:async';
import 'dart:io' show NetworkInterface;
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/failure.dart';
import 'request_meta.dart';

enum NetStatus {
  /// First probe not answered yet. Nothing is blocked while in this state.
  checking,

  /// Our API answered.
  online,

  /// A network interface is up but our API does not answer (Wi-Fi without internet, captive portal,
  /// server down).
  limited,

  /// No network interface at all (airplane mode, Wi-Fi and data off).
  offline,

  /// A network interface exists and the API is not serving: it answered 502/503/504, or two
  /// requests in a row timed out. We retry by ourselves; this is never "no internet".
  serverBusy,
}

@immutable
class NetState {
  final NetStatus status;

  /// A request has been running for more than [ConnectivityService.slowAfter].
  final bool slow;
  const NetState(this.status, {this.slow = false});

  /// The API is known not to be serving (no connection, limited, or busy).
  bool get degraded =>
      status == NetStatus.offline ||
      status == NetStatus.limited ||
      status == NetStatus.serverBusy;

  @override
  bool operator ==(Object other) =>
      other is NetState && other.status == status && other.slow == slow;
  @override
  int get hashCode => Object.hash(status, slow);
  @override
  String toString() => 'NetState($status, slow: $slow)';
}

/// True when OUR API host answered the probe with ANY HTTP status. Never an external host.
typedef ApiProbe = Future<bool> Function();

/// True when some non-loopback network interface is up (no lookup, no traffic).
typedef NetworkPresence = Future<bool> Function();

/// Where the app stands with its own API: checking, online, limited, offline.
///
/// - Probes only the API (never connectivity_plus alone, never google.com or a DNS lookup).
/// - A probe is capped at [probeTimeout]; [check] is never awaited by UI.
/// - Probes run at start, on resume, after a failed request, from the banner's retry, and,
///   while not online, on a 5 s, 15 s, 30 s schedule (with jitter) that stops in the
///   background and ends as soon as the API answers.
class ConnectivityService extends StateNotifier<NetState>
    with WidgetsBindingObserver {
  static const probeTimeout = Duration(seconds: 8);
  static const slowAfter = Duration(seconds: 6);
  static const retrySchedule = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  final ApiProbe _probe;
  final NetworkPresence _hasNetwork;
  final math.Random _random;
  final bool _observe;

  Timer? _retryTimer;
  int _attempt = 0;
  bool _inBackground = false;
  Future<void>? _running;

  /// Counts real HTTP answers seen from the API. A probe that started before the latest answer
  /// and then fails is stale evidence: the answer wins.
  int _responses = 0;

  /// Consecutive timeouts (real requests and probes) since the last answer.
  int _timeouts = 0;

  /// Gateway answers (502/503/504) noted while a probe was running.
  int _busyNotes = 0;
  bool _probeTimedOut = false;

  ConnectivityService(this._probe,
      {NetworkPresence? hasNetwork, math.Random? random, bool observe = true})
      : _hasNetwork = hasNetwork ?? defaultNetworkPresence,
        _random = random ?? math.Random(),
        _observe = observe,
        super(const NetState(NetStatus.checking)) {
    if (_observe) WidgetsBinding.instance.addObserver(this);
  }

  /// Interfaces other than loopback with an address. Errors count as "present" (the probe decides).
  static Future<bool> defaultNetworkPresence() async {
    try {
      final all = await NetworkInterface.list(includeLoopback: false);
      return all.any((i) => i.addresses.isNotEmpty);
    } catch (_) {
      return true;
    }
  }

  /// Fire and forget at app start.
  void start() => unawaited(check());

  /// One probe now (single flight). Never throws.
  Future<void> check() =>
      _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    var ok = false;
    _probeTimedOut = false;
    final responsesAtStart = _responses;
    final busyAtStart = _busyNotes;
    try {
      ok = await _probe().timeout(probeTimeout, onTimeout: () {
        _probeTimedOut = true;
        return false;
      });
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (!ok && _responses != responsesAtStart) {
      // A real request was answered while the probe was waiting: the API is reachable.
      ok = true;
    }
    if (ok && _busyNotes != busyAtStart && _responses == responsesAtStart) {
      // The probe was answered with 502/503/504: reachable, but not serving.
      _setBusy();
      return;
    }
    if (ok) {
      _attempt = 0;
      _timeouts = 0;
      state = NetState(NetStatus.online, slow: state.slow);
      return;
    }
    if (_probeTimedOut) {
      _timeouts++;
    } else {
      _timeouts = 0;
    }
    final present = await _hasNetwork();
    if (!mounted) return;
    state = NetState(!present
        ? NetStatus.offline
        : _timeouts >= 2
            ? NetStatus.serverBusy
            : NetStatus.limited);
    _scheduleRetry();
  }

  /// The probe gave up on its own clock (called by [apiHealthProbe]).
  void noteProbeTimeout() => _probeTimedOut = true;

  void _setBusy() {
    state = NetState(NetStatus.serverBusy, slow: state.slow);
    _scheduleRetry();
  }

  /// The API answered 502/503/504 (after the request's own retries, or to the probe): a network
  /// exists, the server is busy. Never "no internet".
  void reportServerBusy() {
    _busyNotes++;
    if (_running != null) return; // the running probe decides with this note
    _timeouts = 0;
    if (state.status != NetStatus.serverBusy) _setBusy();
  }

  /// A real request ended on a timeout. The first one asks the probe; two in a row mean the
  /// server (or the path to it) is too slow: serverBusy when a network interface exists.
  void reportTimeout() {
    _timeouts++;
    if (_timeouts >= 2) {
      unawaited(_busyIfNetwork());
    } else {
      reportTransportFailure();
    }
  }

  Future<void> _busyIfNetwork() async {
    if (!await _hasNetwork() || !mounted) return;
    if (state.status != NetStatus.serverBusy) _setBusy();
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_inBackground || state.status == NetStatus.online) return;
    final base = retrySchedule[math.min(_attempt, retrySchedule.length - 1)];
    _attempt++;
    final jitter = 0.8 + 0.4 * _random.nextDouble(); // 80% .. 120%
    _retryTimer = Timer(
        Duration(milliseconds: (base.inMilliseconds * jitter).round()),
        () => unawaited(check()));
  }

  /// An HTTP response arrived from the API: it is reachable.
  void reportResponse() {
    _responses++;
    _timeouts = 0;
    if (state.status != NetStatus.online) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _attempt = 0;
      state = NetState(NetStatus.online, slow: state.slow);
    }
  }

  /// A request failed at transport level: find out whether it is the network or the API.
  void reportTransportFailure() {
    if (state.status == NetStatus.online ||
        state.status == NetStatus.checking) {
      unawaited(check());
    }
  }

  /// A request crossed (or came back under) [slowAfter].
  void reportSlow(bool slow) {
    if (state.slow != slow) state = NetState(state.status, slow: slow);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _inBackground = false;
      unawaited(check());
    } else {
      // Stop all timers while backgrounded.
      _inBackground = true;
      _retryTimer?.cancel();
      _retryTimer = null;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    if (_observe) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// One request outcome worth showing in the closed-testing diagnostics line: the URL PATH (never
/// the query, never a token or an email) plus the HTTP status, or the exception type when no
/// response arrived.
@immutable
class NetEvent {
  final String path;
  final int? status;
  final String? error;
  const NetEvent(this.path, {this.status, this.error});

  /// A 2xx answer: not worth reporting as a problem.
  bool get ok => status != null && status! >= 200 && status! < 300;

  /// "/orders  401" or "/orders  connectionError/SocketException".
  String get line => '$path  ${status ?? error ?? ''}';

  static final _opaque = RegExp(r'^[A-Za-z0-9_\-.~]{24,}$');

  /// Keeps only the path; masks segments that could carry a secret (an email, a long token).
  static String sanitizePath(String raw) {
    final cut = raw.split('?').first.split('#').first;
    final parts = cut.split('/').map((seg) {
      if (seg.contains('@') || seg.contains('%40') || _opaque.hasMatch(seg)) {
        return ':x';
      }
      return seg;
    });
    return parts.join('/');
  }

  /// Exception type only (`connectionError/SocketException`): messages can hold hosts or URLs.
  static String errorType(DioException e) {
    final inner = e.error;
    return inner == null || inner is Failure
        ? e.type.name
        : '${e.type.name}/${inner.runtimeType}';
  }

  @override
  bool operator ==(Object other) =>
      other is NetEvent &&
      other.path == path &&
      other.status == status &&
      other.error == error;
  @override
  int get hashCode => Object.hash(path, status, error);
}

/// The real probe, against OUR API host only. ANY HTTP answer (200 to 5xx, 401, 404, 429) means
/// the network works and the API host is reachable; only DNS failure, refused connection, TLS
/// failure or no answer within [budget] count as unreachable.
///
/// GET /health first; a 404/405 there (older API) falls back to GET /app-config. [budget] caps
/// the whole probe, both requests included. Never sends credentials.
ApiProbe apiHealthProbe(
  String apiBase, {
  Dio? dio,
  Duration budget = ConnectivityService.probeTimeout,
  void Function(NetEvent)? onEvent,
  void Function()? onBusy,
  void Function()? onTimedOut,
}) {
  final client = dio ??
      (Dio(BaseOptions(
        baseUrl: apiBase,
        connectTimeout: budget,
        sendTimeout: budget,
        receiveTimeout: budget,
        validateStatus: (_) => true,
        headers: {'X-Client': 'native'},
      ))
        ..interceptors.add(const RequestMetaInterceptor()));
  Future<bool> attempt(CancelToken cancel) async {
    for (final path in const ['/health', '/app-config']) {
      try {
        final r = await client.get<Object?>(path, cancelToken: cancel);
        final s = r.statusCode ?? 0;
        onEvent?.call(NetEvent(path, status: s));
        // Older API without /health: ask a route that surely exists.
        if (s == 404 || s == 405) continue;
        if (s == 502 || s == 503 || s == 504) onBusy?.call();
        return true;
      } on DioException catch (e) {
        if (e.response != null) {
          // A response arrived (e.g. undecodable body): the host answered.
          onEvent?.call(NetEvent(path, status: e.response!.statusCode));
          return true;
        }
        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.sendTimeout ||
            e.type == DioExceptionType.receiveTimeout) {
          onTimedOut?.call();
        }
        onEvent?.call(NetEvent(path, error: NetEvent.errorType(e)));
        return false;
      }
    }
    // Both answered 404/405: the server is there.
    return true;
  }

  return () async {
    final cancel = CancelToken();
    try {
      return await attempt(cancel).timeout(budget, onTimeout: () {
        cancel.cancel('probe budget');
        onTimedOut?.call();
        onEvent?.call(const NetEvent('/health', error: 'timeout'));
        return false;
      });
    } catch (_) {
      return false;
    }
  };
}
