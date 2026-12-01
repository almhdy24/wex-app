import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/connectivity_service.dart';

/// Scripted API probe: [answer] decides each call; [hang] never completes (WiFi without internet).
class _Probe {
  int calls = 0;
  bool hang = false;
  bool answer = false;
  Future<bool> call() {
    calls++;
    if (hang) return Completer<bool>().future;
    return Future.value(answer);
  }
}

ConnectivityService _svc(_Probe p, {bool network = true}) =>
    ConnectivityService(p.call,
        hasNetwork: () async => network, random: Random(1), observe: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('start never blocks: it returns at once in the checking state', () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p);
      s.start(); // fire and forget
      expect(s.state.status, NetStatus.checking);
      expect(p.calls, 1);
      s.dispose();
    });
  });

  test('WiFi without internet: limited within 8 s (probe hangs)', () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p)..start();
      fa.elapse(const Duration(milliseconds: 7900));
      expect(s.state.status, NetStatus.checking);
      fa.elapse(const Duration(milliseconds: 200));
      expect(s.state.status, NetStatus.limited);
      s.dispose();
    });
  });

  test('no network interface at all: offline', () {
    fakeAsync((fa) {
      final p = _Probe();
      final s = _svc(p, network: false)..start();
      fa.flushMicrotasks();
      expect(s.state.status, NetStatus.offline);
      s.dispose();
    });
  });

  test('API answers: online, and nothing is scheduled afterwards', () {
    fakeAsync((fa) {
      final p = _Probe()..answer = true;
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      expect(s.state.status, NetStatus.online);
      fa.elapse(const Duration(minutes: 5));
      expect(p.calls, 1);
      s.dispose();
    });
  });

  test('retries at about 5 s, 15 s, 30 s (with jitter), then keeps 30 s', () {
    fakeAsync((fa) {
      final p = _Probe();
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      expect(p.calls, 1);
      // 1st retry: 4..6 s after the first failure
      fa.elapse(const Duration(milliseconds: 3900));
      expect(p.calls, 1);
      fa.elapse(const Duration(milliseconds: 2200));
      expect(p.calls, 2);
      // 2nd retry: 12..18 s
      fa.elapse(const Duration(milliseconds: 11900));
      expect(p.calls, 2);
      fa.elapse(const Duration(milliseconds: 6200));
      expect(p.calls, 3);
      // 3rd and later: 24..36 s
      fa.elapse(const Duration(milliseconds: 23900));
      expect(p.calls, 3);
      fa.elapse(const Duration(milliseconds: 12200));
      expect(p.calls, 4);
      fa.elapse(const Duration(seconds: 37));
      expect(p.calls, 5);
      s.dispose();
    });
  });

  test('recovers on its own when the API comes back, then stops probing', () {
    fakeAsync((fa) {
      final p = _Probe();
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      expect(s.state.status, NetStatus.limited);
      p.answer = true;
      fa.elapse(const Duration(seconds: 7));
      expect(s.state.status, NetStatus.online);
      final calls = p.calls;
      fa.elapse(const Duration(minutes: 3));
      expect(p.calls, calls);
      s.dispose();
    });
  });

  test('backgrounded: all retries stop; resume probes at once and recovers',
      () {
    fakeAsync((fa) {
      final p = _Probe();
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      final calls = p.calls;
      fa.elapse(const Duration(minutes: 5));
      expect(p.calls, calls, reason: 'no probe while in the background');
      p.answer = true;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      fa.flushMicrotasks();
      expect(p.calls, calls + 1);
      expect(s.state.status, NetStatus.online);
      s.dispose();
    });
  });

  test('a probe still running when the app is backgrounded schedules no retry',
      () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p)..start();
      fa.elapse(const Duration(seconds: 1));
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      fa.elapse(const Duration(seconds: 8)); // the probe gives up: limited
      expect(s.state.status, NetStatus.limited);
      fa.elapse(const Duration(minutes: 5));
      expect(p.calls, 1, reason: 'nothing runs while backgrounded');
      s.dispose();
    });
  });

  test('a failed request while online triggers a probe; a response recovers',
      () {
    fakeAsync((fa) {
      final p = _Probe()..answer = true;
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      expect(s.state.status, NetStatus.online);
      p.answer = false;
      s.reportTransportFailure();
      fa.flushMicrotasks();
      expect(p.calls, 2);
      expect(s.state.status, NetStatus.limited);
      s.reportResponse(); // any HTTP answer proves the API is reachable
      expect(s.state.status, NetStatus.online);
      s.dispose();
    });
  });

  test('slow flag follows the reports and does not change the status', () {
    fakeAsync((fa) {
      final p = _Probe()..answer = true;
      final s = _svc(p)..start();
      fa.flushMicrotasks();
      s.reportSlow(true);
      expect(s.state, const NetState(NetStatus.online, slow: true));
      s.reportSlow(false);
      expect(s.state, const NetState(NetStatus.online));
      s.dispose();
    });
  });

  test('only one probe runs at a time', () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p);
      s.start();
      s.reportTransportFailure();
      unawaited(s.check());
      expect(p.calls, 1);
      s.dispose();
    });
  });

  test(
      'a real response that arrives while the probe runs beats a late probe failure',
      () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p)..start();
      fa.elapse(const Duration(seconds: 2));
      s.reportResponse(); // /products answered while the probe was still waiting
      expect(s.state.status, NetStatus.online);
      fa.elapse(const Duration(seconds: 7)); // the probe now gives up
      expect(s.state.status, NetStatus.online,
          reason: 'stale probe result must not override fresher evidence');
      fa.elapse(const Duration(minutes: 2));
      expect(p.calls, 1, reason: 'and no retry is scheduled');
      s.dispose();
    });
  });

  test(
      'a probe that fails with no response since it started still flags limited',
      () {
    fakeAsync((fa) {
      final p = _Probe()..hang = true;
      final s = _svc(p)..start();
      fa.elapse(const Duration(seconds: 9));
      expect(s.state.status, NetStatus.limited);
      s.dispose();
    });
  });
}
