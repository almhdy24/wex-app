import 'dart:async';

import 'package:wex_app/core/network/net_monitor.dart';
import 'package:wex_app/core/network/net_probe.dart';

/// A scripted probe: each call takes [delay] (fake-async friendly) and answers [ok]. [calls]
/// records the time (relative to [t0]) every call started.
class FakeProbe {
  bool ok;
  Duration delay;
  int calls = 0;
  final starts = <Duration>[];
  final Duration Function() elapsed;

  /// A failing probe that still got an HTTP answer (5xx): the host was reached.
  bool answered = false;
  FakeProbe(this.elapsed, {this.ok = true, this.delay = Duration.zero});

  Future<ProbeResult> call([Object? _]) async {
    calls++;
    starts.add(elapsed());
    final d = delay, o = ok, a = answered;
    if (d > Duration.zero) await Future<void>.delayed(d);
    return ProbeResult(o, d, answered: o || a);
  }
}

/// A monitor frozen in a given state, for widget tests: [retry] is only counted.
class FixedNet extends NetMonitor {
  int retries = 0;
  FixedNet(NetIssue? issue, {bool backOnline = false})
      : super((_) async => const ProbeResult.failed(),
            (_) async => const ProbeResult.failed(),
            interface: () async => true, observe: false) {
    state = NetState(issue, backOnline);
  }

  @override
  Future<void> retry() async => retries++;
}
