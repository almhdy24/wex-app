import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/net_config.dart';
import 'package:wex_app/core/network/net_monitor.dart';
import 'package:wex_app/core/network/net_probe.dart' show NetworkKind;

import 'support/net_fakes.dart';

const _ms = Duration(milliseconds: 1);
Duration ms(int n) => _ms * n;
Duration sec(num n) => Duration(milliseconds: (n * 1000).round());

/// One scripted world: a monitor, fake probes, and a timeline of every state change.
class Rig {
  final FakeAsync fa;
  late final FakeProbe probe, health;
  bool interface = true;
  late final NetMonitor m;
  final timeline = <(Duration, NetState)>[];
  final base = DateTime(2026, 1, 1);

  Rig(this.fa, {NetConfig config = NetConfig.defaults}) {
    probe = FakeProbe(() => fa.elapsed);
    health = FakeProbe(() => fa.elapsed);
    m = NetMonitor((_) => probe.call(), (_) => health.call(),
        interface: () async => interface,
        kind: () async => NetworkKind.other,
        config: config,
        now: () => base.add(fa.elapsed),
        observe: false);
    m.addListener((s) => timeline.add((fa.elapsed, s)), fireImmediately: false);
  }

  void at(num seconds) {
    final d = sec(seconds) - fa.elapsed;
    if (d > Duration.zero) fa.elapse(d);
  }

  NetIssue? get issue => m.state.issue;

  /// "appears 15.0s slowNetwork" lines.
  List<String> lines() => [
        for (final (t, s) in timeline)
          '${(t.inMilliseconds / 1000).toStringAsFixed(1).padLeft(6)} s  '
              '${s.issue?.name ?? (s.backOnline ? 'back_online (note)' : 'line hidden')}'
      ];
}

void run(String name, void Function(Rig r) body,
    {NetConfig config = NetConfig.defaults}) {
  test(name, () => fakeAsync((fa) => body(Rig(fa, config: config))));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('slow section (table)', () {
    for (final c in [
      // (name, probe RTT, health RTT, health ok, expected issue, appears at seconds)
      ('probe 3.0 s', 3000, 100, true, NetIssue.slowNetwork, 15.0),
      ('probe 0.4 s, health fast', 400, 100, true, null, null),
      (
        'probe 1.2 s, health 3.5 s',
        1200,
        3500,
        true,
        NetIssue.slowServer,
        15.5
      ),
      ('probe 2.0 s (between the limits)', 2000, 100, true, null, null),
      ('probe 1.2 s, health 2.9 s', 1200, 2900, true, null, null),
    ]) {
      run(c.$1, (r) {
        r.probe.delay = ms(c.$2);
        r.health.delay = ms(c.$3);
        r.m.loadStarted();
        r.at(11.9);
        expect(r.issue, isNull, reason: 'a section at 11.9 s shows nothing');
        expect(r.probe.calls, 0, reason: 'no probe before slow_after');
        r.at(30);
        expect(r.issue, c.$5);
        if (c.$6 != null) {
          final first = r.timeline.first;
          expect(first.$1, sec(c.$6!), reason: 'appears right after the probe');
        } else {
          expect(r.timeline, isEmpty, reason: 'both fast: keep the skeleton');
          expect(r.probe.calls, 1);
          expect(r.health.calls, 1);
        }
      });
    }

    run('a section that ends at 11 s never probes', (r) {
      final t = r.m.loadStarted();
      r.at(11);
      r.m.loadFinished(t, ok: true);
      r.at(600);
      expect(r.probe.calls + r.health.calls, 0);
      expect(r.timeline, isEmpty);
    });

    run('slow line clears when the slow section finishes (after min display)',
        (r) {
      r.probe.delay = ms(3000);
      final t = r.m.loadStarted();
      r.at(16);
      expect(r.issue, NetIssue.slowNetwork);
      r.m.loadFinished(t, ok: true);
      r.at(16.5);
      expect(r.issue, NetIssue.slowNetwork, reason: 'kept for 4 s');
      r.at(19.1);
      expect(r.issue, isNull);
    });
  });

  group('no internet', () {
    run('request fails, probes fail twice 2 s apart: shown after the 2nd round',
        (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(23.9);
      expect(r.issue, isNull);
      r.at(24.0);
      expect(r.issue, NetIssue.noInternet);
      expect(r.probe.starts, [sec(20), sec(22)], reason: 'probes 2 s apart');
      expect(r.health.starts, [sec(20), sec(24)],
          reason: 'our second attempt is 4 s after the first');
    });

    run('with real timeouts (probes 4 s, health 5 s) the decision is at 30 s',
        (r) {
      r.probe.ok = false;
      r.probe.delay = sec(4);
      r.health.ok = false;
      r.health.delay = sec(5);
      r.at(20);
      r.m.requestFailed();
      r.at(29.9);
      expect(r.issue, isNull);
      r.at(30.0);
      expect(r.issue, NetIssue.noInternet);
    });

    run('one probe answering means the internet works: no no_internet', (r) {
      r.probe.ok = true;
      r.health.ok = true;
      r.at(20);
      r.m.requestFailed();
      r.at(60);
      expect(r.issue, isNull);
      expect(r.probe.calls, 1);
    });

    run('our server answers although the probes fail: nothing shown', (r) {
      r.probe.ok = false;
      r.health.ok = true;
      r.at(20);
      r.m.requestFailed();
      r.at(60);
      expect(r.timeline, isEmpty);
    });
  });

  group('device offline', () {
    run('no interface: shown after the 2 s debounce, not before', (r) {
      r.interface = false;
      r.at(10);
      r.m.interfaceChanged(present: false);
      r.at(11.9);
      expect(r.issue, isNull);
      r.at(12.0);
      expect(r.issue, NetIssue.deviceOffline);
      expect(r.probe.calls, 0, reason: 'no traffic when there is no interface');
    });

    run('an interface that returns within 2 s shows nothing', (r) {
      r.at(10);
      r.m.interfaceChanged(present: false);
      r.at(11);
      r.m.interfaceChanged(present: true);
      r.at(30);
      expect(r.timeline, isEmpty);
    });

    run('a request failing with no interface goes the same way', (r) {
      r.interface = false;
      r.at(10);
      r.m.requestFailed();
      r.at(11.9);
      expect(r.issue, isNull);
      r.at(12.0);
      expect(r.issue, NetIssue.deviceOffline);
    });

    run('interface back: one check, line hides', (r) {
      r.interface = false;
      r.at(10);
      r.m.interfaceChanged(present: false);
      r.at(12);
      r.interface = true;
      r.m.interfaceChanged(present: true);
      r.at(20);
      expect(r.issue, isNull);
      expect(r.probe.calls, 1);
    });
  });

  group('server down', () {
    run('probe ok + /health failing twice', (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(23.9);
      expect(r.issue, isNull);
      r.at(24.0);
      expect(r.issue, NetIssue.serverDown);
      expect(r.health.starts, [sec(20), sec(24)]);
    });

    run('/health failing once then answering 204: nothing', (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(21);
      r.health.ok = true;
      r.at(60);
      expect(r.timeline, isEmpty);
    });

    run('recovery on the first successful request', (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(24);
      final t = r.m.loadStarted();
      r.at(30);
      r.m.loadFinished(t, ok: true);
      expect(r.issue, isNull);
    });
  });

  group('first 3 s and minimum display', () {
    run('a failure verdict reached at 1 s waits for 3 s', (r) {
      final cfg = NetConfig.fromJson({'fail_retry_gap_ms': 500});
      r.m.updateConfig(cfg);
      r.probe.ok = false;
      r.health.ok = false;
      r.interface = true;
      r.at(0.2);
      r.m.requestFailed();
      r.at(2.9);
      expect(r.issue, isNull, reason: 'nothing in the first 3 s');
      r.at(3.0);
      expect(r.issue, NetIssue.noInternet);
    });

    run('device offline at app start: not before 3 s', (r) {
      r.interface = false;
      r.m.start();
      r.at(2.9);
      expect(r.issue, isNull);
      r.at(3.0);
      expect(r.issue, NetIssue.deviceOffline);
    });

    run('a line stays at least 4 s, then goes without a back-online note', (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(24);
      final t = r.m.loadStarted();
      r.at(25);
      r.m.loadFinished(t, ok: true);
      r.at(27.9);
      expect(r.issue, NetIssue.noInternet);
      r.at(28.0);
      expect(r.issue, isNull);
      expect(r.m.state.backOnline, isFalse, reason: 'visible 4 s: no note');
    });
  });

  group('back online', () {
    for (final c in [
      ('visible 16 s: the note shows for 2 s', 16.0, true),
      ('visible exactly 10 s: no note', 10.0, false),
      ('visible 10.1 s: the note shows', 10.1, true),
      ('visible 5 s: no note', 5.0, false),
    ]) {
      run(c.$1, (r) {
        r.probe.ok = false;
        r.health.ok = false;
        r.at(20);
        r.m.requestFailed();
        r.at(24); // shown at 24
        final t = r.m.loadStarted();
        r.at(24 + c.$2);
        r.m.loadFinished(t, ok: true);
        r.at(24 + c.$2 + 0.01);
        expect(r.issue, isNull);
        expect(r.m.state.backOnline, c.$3);
        if (c.$3) {
          r.at(24 + c.$2 + 1.9);
          expect(r.m.state.backOnline, isTrue);
          r.at(24 + c.$2 + 2.0);
          expect(r.m.state.backOnline, isFalse, reason: 'note lasts 2 s');
        }
      });
    }
  });

  group('no polling while healthy', () {
    run('ten minutes of fast sections and nothing else: zero probe calls', (r) {
      for (var i = 0; i < 60; i++) {
        final t = r.m.loadStarted();
        r.at(i * 10 + 2);
        r.m.loadFinished(t, ok: true);
      }
      r.at(700);
      expect(r.probe.calls, 0);
      expect(r.health.calls, 0);
      expect(r.timeline, isEmpty);
    });

    run('API-level 4xx/5xx answers (ok: false, no requestFailed) change nothing',
        (r) {
      for (var i = 0; i < 20; i++) {
        final t = r.m.loadStarted();
        r.at(i * 3 + 1);
        r.m.loadFinished(t, ok: false);
      }
      r.at(400);
      expect(r.probe.calls + r.health.calls, 0);
      expect(r.timeline, isEmpty);
    });

    run('lifecycle resume while healthy does not probe', (r) {
      r.m.didChangeAppLifecycleState(AppLifecycleState.paused);
      r.at(100);
      r.m.didChangeAppLifecycleState(AppLifecycleState.resumed);
      r.at(200);
      expect(r.probe.calls + r.health.calls, 0);
    });
  });

  group('auto-retry', () {
    run('30 s, then 60 s, then 120 s (capped); recovery hides the line', (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(24);
      final shown = r.health.calls;
      r.at(400);
      final starts = r.health.starts.skip(shown).toList();
      expect(starts, [sec(54), sec(114), sec(234), sec(354)]);
      expect(r.issue, NetIssue.noInternet);
    });

    run('stops in the background, checks at once on resume', (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(40);
      r.m.didChangeAppLifecycleState(AppLifecycleState.paused);
      final before = r.health.calls;
      r.at(1000);
      expect(r.health.calls, before, reason: 'no retries while in background');
      r.health.ok = true;
      r.m.didChangeAppLifecycleState(AppLifecycleState.resumed);
      r.at(1001);
      expect(r.health.calls, before + 1);
      expect(r.issue, isNull, reason: 'recovered on resume');
    });

    run('the retry action rechecks now and a pass hides the line', (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(30);
      r.health.ok = true;
      r.probe.ok = true;
      r.m.retry();
      r.at(31);
      expect(r.issue, isNull);
    });

    run('recheck turns no_internet into server_down when probes work again',
        (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.at(20);
      r.m.requestFailed();
      r.at(25);
      expect(r.issue, NetIssue.noInternet);
      r.probe.ok = true;
      r.at(60);
      expect(r.issue, NetIssue.serverDown);
    });
  });

  group('thresholds from app-config', () {
    test('bundled defaults', () {
      const d = NetConfig.defaults;
      expect(d.slowAfter, ms(12000));
      expect(d.probeSlow, ms(2500));
      expect(d.probeFast, ms(1500));
      expect(d.healthSlow, ms(3000));
      expect(d.probeTimeout, ms(4000));
      expect(d.healthTimeout, ms(5000));
      expect(d.graceFirst, ms(3000));
      expect(d.minDisplay, ms(4000));
      expect(d.backOnlineMinVisible, ms(10000));
      expect(d.backOnlineShow, ms(2000));
      expect(d.retryInterval, ms(30000));
      expect(d.failRetryGap, ms(4000));
      expect(d.probeRetryGap, ms(2000));
      expect(d.deviceOfflineDebounce, ms(2000));
      expect(d.probes, [
        'https://connectivitycheck.gstatic.com/generate_204',
        'https://www.cloudflare.com/cdn-cgi/trace',
      ]);
    });

    for (final raw in <Object?>[
      null,
      'x',
      42,
      <Object?>[],
      <String, Object?>{},
      {'slow_after_ms': -5, 'probes': <Object?>[]},
      {'slow_after_ms': 'soon', 'probes': 'nope'},
      {
        'probes': ['ftp://x', '', 7, 'not a url']
      },
    ]) {
      test('absent or invalid -> defaults: $raw', () {
        expect(NetConfig.fromJson(raw), NetConfig.defaults);
      });
    }

    test('valid values are read, the rest stay default', () {
      final c = NetConfig.fromJson({
        'slow_after_ms': 5000,
        'probe_slow_ms': 1000,
        'retry_interval_ms': 10000,
        'probes': ['https://a.example/204', 'bad', 'http://b.example/x'],
      });
      expect(c.slowAfter, ms(5000));
      expect(c.probeSlow, ms(1000));
      expect(c.retryInterval, ms(10000));
      expect(c.probeTimeout, ms(4000));
      expect(c.probes, ['https://a.example/204', 'http://b.example/x']);
    });

    run('a monitor uses the thresholds it was given', (r) {
      r.m.updateConfig(NetConfig.fromJson({'slow_after_ms': 5000}));
      r.probe.delay = ms(3000);
      r.m.loadStarted();
      r.at(4.9);
      expect(r.probe.calls, 0);
      r.at(5.1);
      expect(r.probe.calls, 1);
      r.at(9);
      expect(r.issue, NetIssue.slowNetwork);
    });
  });

  group('event timelines (printed)', () {
    void show(String title, Rig r, List<String> story) {
      // ignore: avoid_print
      print('\nTIMELINE $title\n${[...story, ...r.lines()].join('\n')}');
    }

    test('slow user network', () {
      fakeAsync((fa) {
        final r = Rig(fa);
        r.probe.delay = sec(3);
        r.health.delay = ms(200);
        final t = r.m.loadStarted();
        r.at(20);
        r.m.loadFinished(t, ok: true);
        r.at(30);
        show('slow user network', r, [
          '   0.0 s  section starts loading (home), 12 s slow_after',
          '  12.0 s  independent probe starts (RTT will be 3.0 s) + /health',
          '  20.0 s  section finishes (2xx)',
        ]);
        expect(r.timeline.first.$1, sec(15));
      });
    });

    test('no internet', () {
      fakeAsync((fa) {
        final r = Rig(fa);
        r.probe
          ..ok = false
          ..delay = sec(4);
        r.health
          ..ok = false
          ..delay = sec(5);
        r.at(6);
        r.m.requestFailed();
        r.at(40);
        r.probe
          ..ok = true
          ..delay = Duration.zero;
        r.health
          ..ok = true
          ..delay = Duration.zero;
        final t = r.m.loadStarted();
        r.at(41);
        r.m.loadFinished(t, ok: true);
        r.at(60);
        show('no internet', r, [
          '   6.0 s  our request fails (transport); probes + /health start',
          '          probes fail at 10.0 s, retry at 12.0 s, fail at 16.0 s; /health fails at 11.0 s and 16.0 s',
          '  41.0 s  first successful request',
        ]);
        expect(r.timeline.first.$1, sec(16));
      });
    });

    test('server down', () {
      fakeAsync((fa) {
        final r = Rig(fa);
        r.probe.delay = ms(300);
        r.health
          ..ok = false
          ..delay = ms(100);
        r.at(8);
        r.m.requestFailed();
        r.at(100);
        r.health.ok =
            true; // the server comes back; found by the 30 s / 60 s retries
        r.at(200);
        show('server down', r, [
          '   8.0 s  our request fails (503); probe ok (0.3 s), /health 503',
          '          second /health attempt at 12.0 s fails (0.1 s) -> server_down at 12.1 s',
          '  auto-retry at 42.1 s: /health still 503; /health answers 204 from 100 s;',
          '          auto-retry at 102.1 s passes -> line hides (visible > 10 s: back-online note 2 s)',
        ]);
        expect(r.timeline.first.$1, sec(12.1));
      });
    });
  });
}
