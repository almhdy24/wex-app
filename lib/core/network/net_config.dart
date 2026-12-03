import 'package:flutter/foundation.dart';

/// Thresholds and probe list of the network-state logic, from `/app-config` `network`
/// (every key optional). Anything absent or invalid falls back to the bundled default.
@immutable
class NetConfig {
  /// A section loading longer than this may be judged slow.
  final Duration slowAfter;

  /// Independent probe RTT above this: slow_network.
  final Duration probeSlow;

  /// Independent probe RTT at or below this, with a slow /health: slow_server.
  final Duration probeFast;

  /// /health slower than this (while the probe is fast): slow_server.
  final Duration healthSlow;
  final Duration probeTimeout;
  final Duration healthTimeout;

  /// Nothing is shown during the first part of an app start.
  final Duration graceFirst;

  /// A line, once shown, stays at least this long.
  final Duration minDisplay;

  /// The "back online" note needs the problem line to have been visible longer than this.
  final Duration backOnlineMinVisible;

  /// How long the "back online" note stays.
  final Duration backOnlineShow;

  /// Auto-retry base interval while a line is showing (backs off).
  final Duration retryInterval;

  /// Our request must fail again at least this long after the first failure.
  final Duration failRetryGap;

  /// Gap between two independent probe rounds.
  final Duration probeRetryGap;

  /// The phone must have had no interface for this long before device_offline.
  final Duration deviceOfflineDebounce;

  /// Independent probe URLs (GET, any 2xx counts).
  final List<String> probes;

  const NetConfig({
    this.slowAfter = const Duration(milliseconds: 12000),
    this.probeSlow = const Duration(milliseconds: 2500),
    this.probeFast = const Duration(milliseconds: 1500),
    this.healthSlow = const Duration(milliseconds: 3000),
    this.probeTimeout = const Duration(milliseconds: 4000),
    this.healthTimeout = const Duration(milliseconds: 5000),
    this.graceFirst = const Duration(milliseconds: 3000),
    this.minDisplay = const Duration(milliseconds: 4000),
    this.backOnlineMinVisible = const Duration(milliseconds: 10000),
    this.backOnlineShow = const Duration(milliseconds: 2000),
    this.retryInterval = const Duration(milliseconds: 30000),
    this.failRetryGap = const Duration(milliseconds: 4000),
    this.probeRetryGap = const Duration(milliseconds: 2000),
    this.deviceOfflineDebounce = const Duration(milliseconds: 2000),
    this.probes = defaultProbes,
  });

  static const defaultProbes = [
    'https://connectivitycheck.gstatic.com/generate_204',
    'https://www.cloudflare.com/cdn-cgi/trace',
  ];

  static const defaults = NetConfig();

  /// [raw] is the decoded `network` object (or anything else: then the defaults).
  factory NetConfig.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    const d = NetConfig();
    Duration ms(String key, Duration fallback) {
      final v = raw[key];
      return v is num && v > 0 && v.isFinite
          ? Duration(milliseconds: v.round())
          : fallback;
    }

    final p = raw['probes'];
    final probes = <String>[
      if (p is List)
        for (final u in p)
          if (u is String && _isHttp(u)) u.trim(),
    ];
    return NetConfig(
      slowAfter: ms('slow_after_ms', d.slowAfter),
      probeSlow: ms('probe_slow_ms', d.probeSlow),
      probeFast: ms('probe_fast_ms', d.probeFast),
      healthSlow: ms('health_slow_ms', d.healthSlow),
      probeTimeout: ms('probe_timeout_ms', d.probeTimeout),
      healthTimeout: ms('health_timeout_ms', d.healthTimeout),
      graceFirst: ms('grace_first_ms', d.graceFirst),
      minDisplay: ms('min_display_ms', d.minDisplay),
      backOnlineMinVisible:
          ms('back_online_min_visible_ms', d.backOnlineMinVisible),
      backOnlineShow: ms('back_online_show_ms', d.backOnlineShow),
      retryInterval: ms('retry_interval_ms', d.retryInterval),
      failRetryGap: ms('fail_retry_gap_ms', d.failRetryGap),
      probeRetryGap: ms('probe_retry_gap_ms', d.probeRetryGap),
      deviceOfflineDebounce:
          ms('device_offline_debounce_ms', d.deviceOfflineDebounce),
      probes: probes.isEmpty ? defaultProbes : probes,
    );
  }

  static bool _isHttp(String u) {
    final uri = Uri.tryParse(u.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  @override
  bool operator ==(Object other) =>
      other is NetConfig &&
      other.slowAfter == slowAfter &&
      other.probeSlow == probeSlow &&
      other.probeFast == probeFast &&
      other.healthSlow == healthSlow &&
      other.probeTimeout == probeTimeout &&
      other.healthTimeout == healthTimeout &&
      other.graceFirst == graceFirst &&
      other.minDisplay == minDisplay &&
      other.backOnlineMinVisible == backOnlineMinVisible &&
      other.backOnlineShow == backOnlineShow &&
      other.retryInterval == retryInterval &&
      other.failRetryGap == failRetryGap &&
      other.probeRetryGap == probeRetryGap &&
      other.deviceOfflineDebounce == deviceOfflineDebounce &&
      listEquals(other.probes, probes);

  @override
  int get hashCode => Object.hashAll([
        slowAfter,
        probeSlow,
        probeFast,
        healthSlow,
        probeTimeout,
        healthTimeout,
        graceFirst,
        minDisplay,
        backOnlineMinVisible,
        backOnlineShow,
        retryInterval,
        failRetryGap,
        probeRetryGap,
        deviceOfflineDebounce,
        ...probes,
      ]);
}
