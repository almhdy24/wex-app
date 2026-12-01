import 'dart:async';
import 'dart:io' show NetworkInterface;
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
}

@immutable
class NetState {
  final NetStatus status;

  /// A request has been running for more than [ConnectivityService.slowAfter].
  final bool slow;
  const NetState(this.status, {this.slow = false});

  /// Banner wanted: no connection, a limited one, or a slow one.
  bool get degraded =>
      status == NetStatus.offline || status == NetStatus.limited;

  @override
  bool operator ==(Object other) =>
      other is NetState && other.status == status && other.slow == slow;
  @override
  int get hashCode => Object.hash(status, slow);
  @override
  String toString() => 'NetState($status, slow: $slow)';
}

/// True when OUR API answered the probe (GET /health, 204). Never an external host.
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
  static const probeTimeout = Duration(seconds: 3);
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
    try {
      ok = await _probe().timeout(probeTimeout, onTimeout: () => false);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      _attempt = 0;
      state = NetState(NetStatus.online, slow: state.slow);
      return;
    }
    final present = await _hasNetwork();
    if (!mounted) return;
    state = NetState(present ? NetStatus.limited : NetStatus.offline);
    _scheduleRetry();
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

/// The real probe: GET {api}/health with no auth, 3 s budget, 2xx = reachable.
ApiProbe apiHealthProbe(String apiBase) {
  final dio = Dio(BaseOptions(
    baseUrl: apiBase,
    connectTimeout: ConnectivityService.probeTimeout,
    sendTimeout: ConnectivityService.probeTimeout,
    receiveTimeout: ConnectivityService.probeTimeout,
    validateStatus: (_) => true,
    headers: {'X-Client': 'native'},
  ));
  return () async {
    try {
      final r = await dio.get<Object?>('/health');
      final s = r.statusCode ?? 0;
      return s >= 200 && s < 300;
    } on DioException {
      return false;
    }
  };
}
