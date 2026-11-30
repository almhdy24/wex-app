import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Online/offline state without a connectivity package: [ApiClient] reports every outcome
/// (any HTTP response = online, transport failure = offline) and, while offline, a light
/// probe retries every [probeEvery] and whenever the app returns to the foreground.
class ReachabilityNotifier extends StateNotifier<bool>
    with WidgetsBindingObserver {
  final Future<bool> Function() _probe;
  final Duration probeEvery;
  Timer? _timer;

  ReachabilityNotifier(this._probe,
      {this.probeEvery = const Duration(seconds: 8), bool observe = true})
      : super(true) {
    if (observe) WidgetsBinding.instance.addObserver(this);
  }

  /// Called by the API client. Cheap and idempotent.
  void report(bool online) {
    if (online == state) return;
    state = online;
    _timer?.cancel();
    _timer = null;
    if (!online) {
      _timer = Timer.periodic(probeEvery, (_) => recheck());
    }
  }

  /// Runs one probe now (used by the banner's retry and on resume).
  Future<void> recheck() async {
    final ok = await _probe();
    if (mounted) report(ok);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !this.state) recheck();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
