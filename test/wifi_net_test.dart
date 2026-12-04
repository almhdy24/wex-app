import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/happy_connect.dart';
import 'package:wex_app/core/network/net_config.dart';
import 'package:wex_app/core/network/net_monitor.dart';
import 'package:wex_app/core/network/net_probe.dart';

import 'support/harness.dart';
import 'support/net_fakes.dart';

Duration sec(num n) => Duration(milliseconds: (n * 1000).round());
ResponseBody _s(int s, {Map<String, List<String>>? h}) =>
    ResponseBody.fromString('', s, headers: h ?? {});
Dio _dio(ScriptedAdapter a) =>
    Dio(BaseOptions(validateStatus: (_) => true))..httpClientAdapter = a;
const _cfg = NetConfig(probeTimeout: Duration(milliseconds: 300));

/// A monitor over fake probes and a fake network kind.
class Rig {
  final FakeAsync fa;
  late final FakeProbe probe, health;
  NetworkKind kind;
  late final NetMonitor m;
  final timeline = <(Duration, NetIssue?)>[];
  final base = DateTime(2026, 1, 1);
  Rig(this.fa, {this.kind = NetworkKind.wifi}) {
    probe = FakeProbe(() => fa.elapsed);
    health = FakeProbe(() => fa.elapsed);
    m = NetMonitor((_) => probe.call(), (_) => health.call(),
        interface: () async => true,
        kind: () async => kind,
        now: () => base.add(fa.elapsed),
        observe: false);
    m.addListener((s) => timeline.add((fa.elapsed, s.issue)),
        fireImmediately: false);
  }
  NetIssue? get issue => m.state.issue;
  void to(num s) {
    final d = sec(s) - fa.elapsed;
    if (d > Duration.zero) fa.elapse(d);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  void run(String name, void Function(Rig r) body,
      {NetworkKind kind = NetworkKind.wifi}) {
    test(name, () => fakeAsync((fa) => body(Rig(fa, kind: kind))));
  }

  group('Wi-Fi, independent probes OK, our host unreachable', () {
    run('shows hostUnreachable, never before 3 s, at the second health try',
        (r) {
      r.probe.ok = true;
      r.health.ok = false; // transport failure: answered == false
      r.m.requestFailed(); // t = 0 (app start)
      r.to(2.9);
      expect(r.issue, isNull, reason: 'nothing in the first 3 s');
      r.to(3.9);
      expect(r.issue, isNull, reason: 'second health attempt not done yet');
      r.to(4.1);
      expect(r.issue, NetIssue.hostUnreachable);
      expect(r.timeline.single.$2, NetIssue.hostUnreachable);
    });

    run('on mobile data the same evidence reads as the server being down', (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.m.requestFailed();
      r.to(5);
      expect(r.issue, NetIssue.serverDown);
    }, kind: NetworkKind.cellular);

    run('on Wi-Fi, our host ANSWERED with an error: serverDown, not unreachable',
        (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.health.answered = true; // a 5xx: the host was reached
      r.m.requestFailed();
      r.to(5);
      expect(r.issue, NetIssue.serverDown);
    });

    run('on Wi-Fi with the independent probes failing too: noInternet', (r) {
      r.probe.ok = false;
      r.health.ok = false;
      r.m.requestFailed();
      r.to(6);
      expect(r.issue, NetIssue.noInternet);
    });

    run('retries by itself and clears when the host answers (no tap needed)',
        (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.m.requestFailed();
      r.to(5);
      expect(r.issue, NetIssue.hostUnreachable);
      r.health.ok = true; // the route recovered
      r.to(40); // auto-retry runs 30 s after the line appeared
      expect(r.issue, isNull);
    });

    run('a successful API call clears it', (r) {
      r.probe.ok = true;
      r.health.ok = false;
      r.m.requestFailed();
      r.to(5);
      expect(r.issue, NetIssue.hostUnreachable);
      final t = r.m.loadStarted();
      r.m.loadFinished(t, ok: true);
      r.to(12);
      expect(r.issue, isNull);
    });
  });

  group('our probes: how a host answer is told from no answer', () {
    test('health: 204 ok; 404 and 301 answered but not ok; 500 answered',
        () async {
      for (final (status, ok) in [
        (204, true),
        (404, false),
        (301, false),
        (500, false)
      ]) {
        final a = ScriptedAdapter((o, n) async => _s(status));
        final r = await healthProbe(dio: _dio(a))(_cfg);
        expect(r.ok, ok, reason: '$status');
        expect(r.answered, isTrue, reason: '$status is an answer');
      }
    });

    test('health: a TLS handshake failure is NO answer', () async {
      final a = ScriptedAdapter((o, n) => Future.error(DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
          error: const HandshakeException('bad cert'))));
      final r = await healthProbe(dio: _dio(a))(_cfg);
      expect(r.ok, isFalse);
      expect(r.answered, isFalse);
    });

    test('health: a lookup failure and a connect timeout are NO answer',
        () async {
      for (final e in [
        const SocketException('Failed host lookup'),
        DioException(
            requestOptions: RequestOptions(),
            type: DioExceptionType.connectionTimeout),
      ]) {
        final a = ScriptedAdapter((o, n) => Future.error(e));
        final r = await healthProbe(dio: _dio(a))(_cfg);
        expect(r.answered, isFalse, reason: '$e');
      }
    });

    test('independent probe: 404 or a 301 on every URL is not "internet works"',
        () async {
      for (final s in [404, 301]) {
        final a = ScriptedAdapter((o, n) async => _s(s));
        expect((await independentProbe(dio: _dio(a))(_cfg)).ok, isFalse,
            reason: '$s');
      }
    });

    test('independent probe: one 404 and one 204 is still "internet works"',
        () async {
      final a = ScriptedAdapter(
          (o, n) async => _s(o.uri.host.contains('gstatic') ? 204 : 404));
      expect((await independentProbe(dio: _dio(a))(_cfg)).ok, isTrue);
    });

    test(
        'both probe clients race IPv4 and IPv6 (the same connector as the API)',
        () {
      final d = bareDio(timeout: const Duration(seconds: 4));
      expect(d.httpClientAdapter, isA<WexHttpAdapter>());
    });
  });
}
