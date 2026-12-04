import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'net_config.dart';
import 'net_probe.dart';

/// The one problem line that may be on screen.
enum NetIssue {
  /// The user's own internet is slow (independent probe slow).
  slowNetwork,

  /// The user's internet is fine and our server is slow (/health slow).
  slowServer,

  /// An interface exists, but independent probes and our server both fail.
  noInternet,

  /// No network interface at all (airplane mode, data and Wi-Fi off).
  deviceOffline,

  /// Independent probes work, our /health fails twice with an HTTP answer (5xx, wrong status).
  serverDown,

  /// On Wi-Fi, independent probes work, but nothing of ours could be reached at all (lookup,
  /// connect or handshake failed twice): this network cannot get to the shop. Mobile data may.
  hostUnreachable,
}

@immutable
class NetState {
  /// The line to show, or null.
  final NetIssue? issue;

  /// The short "back online" note (only after a problem line that stayed long enough).
  final bool backOnline;
  const NetState([this.issue, this.backOnline = false]);

  bool get hasIssue => issue != null;

  @override
  bool operator ==(Object other) =>
      other is NetState &&
      other.issue == issue &&
      other.backOnline == backOnline;
  @override
  int get hashCode => Object.hash(issue, backOnline);
  @override
  String toString() =>
      'NetState(${issue?.name ?? (backOnline ? 'backOnline' : 'none')})';
}

/// Decides, from evidence only, whether to tell the user about the network.
///
/// - The user's internet is judged by [IndependentProbe] alone; our server by [HealthProbe]
///   (GET /health) alone. API calls report only their start, end and transport failure here;
///   an API error (4xx, 5xx body) never reaches this class.
/// - Probes run only when a condition starts: a section loading longer than
///   [NetConfig.slowAfter], a request that failed at transport level, or an interface change.
///   Nothing runs while healthy.
/// - A line waits for the grace period of an app start, stays at least [NetConfig.minDisplay],
///   and is followed by "back online" only when it was visible longer than
///   [NetConfig.backOnlineMinVisible].
/// - While a line shows, a recheck runs every [NetConfig.retryInterval] (doubling up to 4x),
///   never in the background.
class NetMonitor extends StateNotifier<NetState> with WidgetsBindingObserver {
  final IndependentProbe _independent;
  final HealthProbe _health;
  final InterfacePresence _interface;
  final NetworkKindProbe _kind;
  final DateTime Function() _now;
  final bool _observe;

  NetConfig _config;
  NetConfig get config => _config;

  late final DateTime _graceUntil;

  // Display machine.
  NetIssue? _desired;
  DateTime? _shownAt;
  Timer? _gate;
  Timer? _backOnlineTimer;

  // Evidence.
  final _loads = <Object>{};
  final _slowLoads = <Object>{};
  final _loadTimers = <Object, Timer>{};
  int _epoch = 0;
  bool _assessing = false;
  bool _rechecking = false;
  Timer? _offlineDebounce;

  // Auto-retry.
  Timer? _retryTimer;
  int _attempt = 0;
  bool _inBackground = false;

  NetMonitor(
    this._independent,
    this._health, {
    InterfacePresence? interface,
    NetworkKindProbe? kind,
    NetConfig config = NetConfig.defaults,
    DateTime Function()? now,
    bool observe = true,
  })  : _interface = interface ?? defaultInterfacePresence,
        _kind = kind ?? defaultNetworkKind,
        _now = now ?? DateTime.now,
        _config = config,
        _observe = observe,
        super(const NetState()) {
    _graceUntil = _now().add(config.graceFirst);
    if (_observe) WidgetsBinding.instance.addObserver(this);
  }

  /// App start: the phone may already have no interface (a local check, no traffic).
  void start() => unawaited(() async {
        if (!await _interface()) _startOfflineDebounce();
      }());

  /// New thresholds from /app-config. Takes effect for everything started afterwards.
  void updateConfig(NetConfig c) => _config = c;

  // ---- inputs from the API layer ------------------------------------------------------------

  /// A request (or background refresh) began. Call [loadFinished] with the same token.
  Object loadStarted() {
    final token = Object();
    _loads.add(token);
    _loadTimers[token] = Timer(_config.slowAfter, () {
      _loadTimers.remove(token);
      if (!_loads.contains(token) || _inBackground) return;
      _slowLoads.add(token);
      unawaited(_assessSlow());
    });
    return token;
  }

  /// The request ended. [ok] is true only for a 2xx answer.
  void loadFinished(Object token, {required bool ok}) {
    _loads.remove(token);
    _loadTimers.remove(token)?.cancel();
    final wasSlow = _slowLoads.remove(token);
    if (!ok) return;
    final issue = state.issue ?? _desired;
    if (issue == NetIssue.noInternet ||
        issue == NetIssue.deviceOffline ||
        issue == NetIssue.serverDown ||
        issue == NetIssue.hostUnreachable) {
      _recovered();
    } else if (wasSlow && _slowLoads.isEmpty) {
      if (issue == NetIssue.slowNetwork || issue == NetIssue.slowServer) {
        _recovered();
      }
    }
  }

  /// A request ended without any answer (transport failure, timeout) or on 502/503/504.
  void requestFailed() => unawaited(_assessFailure());

  /// The phone's interface state changed (a hint, never proof of internet).
  void interfaceChanged({required bool present}) {
    if (!present) {
      _startOfflineDebounce();
      return;
    }
    _offlineDebounce?.cancel();
    if ((state.issue ?? _desired) == NetIssue.deviceOffline) {
      unawaited(_recheck());
    }
  }

  /// The retry action of the line.
  Future<void> retry() {
    _attempt = 0;
    _retryTimer?.cancel();
    return _recheck().whenComplete(_scheduleRetry);
  }

  // ---- evidence -----------------------------------------------------------------------------

  /// A section has been loading for [NetConfig.slowAfter]: one probe round decides.
  Future<void> _assessSlow() async {
    if (_assessing || _rechecking || !mounted) return;
    _assessing = true;
    final epoch = _epoch;
    var escalate = false;
    try {
      final cfg = _config;
      final pf = _independent(cfg), hf = _health(cfg);
      final p = await pf, h = await hf;
      if (!mounted || epoch != _epoch || _slowLoads.isEmpty) return;
      if (!p.ok) return; // the request's own failure decides
      if (p.rtt > cfg.probeSlow) {
        _setDesired(NetIssue.slowNetwork);
      } else if (p.rtt <= cfg.probeFast) {
        if (h.ok && h.rtt > cfg.healthSlow) {
          _setDesired(NetIssue.slowServer);
        } else if (!h.ok) {
          escalate =
              true; // probe fine, /health failing: the failure rules decide
        }
      }
    } finally {
      _assessing = false;
    }
    if (escalate) unawaited(_assessFailure());
  }

  /// A request failed at transport level: first round now, second attempt [NetConfig.failRetryGap]
  /// later, probes twice [NetConfig.probeRetryGap] apart.
  Future<void> _assessFailure() async {
    if (_assessing || _rechecking || !mounted) return;
    if (_inBackground) return;
    _assessing = true;
    final epoch = _epoch;
    try {
      final cfg = _config;
      final t0 = _now();
      if (!await _interface()) {
        if (mounted && epoch == _epoch) _startOfflineDebounce();
        return;
      }
      DateTime? p1End;
      final p1f = _independent(cfg).then((r) {
        p1End = _now();
        return r;
      });
      final h1f = _health(cfg);
      final p1 = await p1f, h1 = await h1f;
      if (!mounted || epoch != _epoch) return;
      if (h1.ok) {
        _recovered();
        return;
      }
      Future<void> until(DateTime t) {
        final d = t.difference(_now());
        return d > Duration.zero ? Future<void>.delayed(d) : Future.value();
      }

      final h2f = until(t0.add(cfg.failRetryGap)).then((_) => _health(cfg));
      final p2f = p1.ok
          ? Future.value(p1)
          : until((p1End ?? t0).add(cfg.probeRetryGap))
              .then((_) => _independent(cfg));
      final h2 = await h2f, p2 = await p2f;
      if (!mounted || epoch != _epoch) return;
      if (h2.ok) {
        _recovered();
      } else if (p1.ok || p2.ok) {
        _setDesired(await _ourHostIssue(h1, h2));
      } else if (await _interface()) {
        _setDesired(NetIssue.noInternet);
      } else {
        _startOfflineDebounce();
      }
    } finally {
      _assessing = false;
    }
  }

  /// One round while a line is showing (auto-retry, retry action, resume, interface back).
  Future<void> _recheck() async {
    if (_rechecking || !mounted) return;
    _rechecking = true;
    final epoch = _epoch;
    var escalate = false;
    try {
      final cfg = _config;
      if (!await _interface()) {
        if (mounted && epoch == _epoch) _setDesired(NetIssue.deviceOffline);
        return;
      }
      final pf = _independent(cfg), hf = _health(cfg);
      final p = await pf, h = await hf;
      if (!mounted || epoch != _epoch) return;
      final cur = state.issue ?? _desired;
      if (h.ok) {
        final still = switch (cur) {
          NetIssue.slowNetwork => p.ok && p.rtt > cfg.probeSlow,
          NetIssue.slowServer =>
            p.ok && p.rtt <= cfg.probeFast && h.rtt > cfg.healthSlow,
          _ => false,
        };
        if (!still) _recovered();
      } else if (cur == NetIssue.slowNetwork || cur == NetIssue.slowServer) {
        escalate = true;
      } else {
        _setDesired(p.ok ? await _ourHostIssue(h, h) : NetIssue.noInternet);
      }
    } finally {
      _rechecking = false;
    }
    if (escalate) unawaited(_assessFailure());
  }

  /// The user's internet works (independent probes) but /health failed. With no HTTP answer from
  /// us at all, on Wi-Fi: this network cannot reach the shop. Otherwise our server is down.
  Future<NetIssue> _ourHostIssue(ProbeResult first, ProbeResult second) async {
    final silent = !first.answered && !second.answered;
    if (silent && await _kind() == NetworkKind.wifi) {
      return NetIssue.hostUnreachable;
    }
    return NetIssue.serverDown;
  }

  void _startOfflineDebounce() {
    if (_offlineDebounce?.isActive ?? false) return;
    _offlineDebounce = Timer(_config.deviceOfflineDebounce, () async {
      if (!mounted) return;
      if (!await _interface()) _setDesired(NetIssue.deviceOffline);
    });
  }

  /// Evidence says all is well: hide the line (after its minimum display).
  void _recovered() {
    _epoch++;
    _offlineDebounce?.cancel();
    _setDesired(null);
  }

  // ---- display ------------------------------------------------------------------------------

  void _setDesired(NetIssue? d) {
    _desired = d;
    _reconcile();
  }

  void _reconcile() {
    _gate?.cancel();
    _gate = null;
    final cur = state.issue;
    final want = _desired;
    if (want == cur) return;
    final now = _now();
    if (want != null && now.isBefore(_graceUntil)) {
      _gate = Timer(_graceUntil.difference(now), _reconcile);
      return;
    }
    if (cur != null) {
      final free = _shownAt!.add(_config.minDisplay);
      if (now.isBefore(free)) {
        _gate = Timer(free.difference(now), _reconcile);
        return;
      }
    }
    _apply(want, cur);
  }

  void _apply(NetIssue? want, NetIssue? cur) {
    final now = _now();
    _backOnlineTimer?.cancel();
    if (want == null) {
      final visible = now.difference(_shownAt!);
      _shownAt = null;
      _retryTimer?.cancel();
      _attempt = 0;
      if (visible > _config.backOnlineMinVisible) {
        state = const NetState(null, true);
        _backOnlineTimer = Timer(_config.backOnlineShow, () {
          if (mounted && state.issue == null) state = const NetState();
        });
      } else {
        state = const NetState();
      }
      return;
    }
    if (cur == null) _attempt = 0;
    _shownAt = now;
    state = NetState(want);
    _scheduleRetry();
  }

  // ---- auto-retry ---------------------------------------------------------------------------

  /// 30 s, then 60 s, then 120 s (capped): only while a line shows and the app is in front.
  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_inBackground || state.issue == null || !mounted) return;
    final factor = 1 << (_attempt > 2 ? 2 : _attempt);
    _retryTimer = Timer(_config.retryInterval * factor, () async {
      _attempt++;
      await _recheck();
      _scheduleRetry();
    });
  }

  @override
  // ignore: avoid_renaming_method_parameters
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _inBackground = false;
      unawaited(() async {
        if (!await _interface()) {
          _startOfflineDebounce();
        } else if (state.issue != null) {
          await _recheck();
          _scheduleRetry();
        }
      }());
    } else {
      _inBackground = true;
      _retryTimer?.cancel();
      _retryTimer = null;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _gate?.cancel();
    _backOnlineTimer?.cancel();
    _offlineDebounce?.cancel();
    for (final t in _loadTimers.values) {
      t.cancel();
    }
    if (_observe) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
