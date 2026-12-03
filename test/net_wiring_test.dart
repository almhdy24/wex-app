import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/errors/failure.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/network/net_monitor.dart';
import 'package:wex_app/core/network/net_probe.dart';
import 'package:wex_app/core/network/swr_cache.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';

import 'support/harness.dart';

class _Repo extends AppConfigRepository {
  final AppConfig cfg;
  _Repo(this.cfg);
  @override
  Future<AppConfig> cached() async => cfg;
  @override
  Future<AppConfig> load() async => cfg;
}

int probeCalls = 0, healthCalls = 0;

ProviderContainer _container(ScriptedAdapter a, {AppConfig? cfg}) {
  probeCalls = healthCalls = 0;
  final client = ApiClient(
      dio: Dio(BaseOptions(
          baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
        ..httpClientAdapter = a,
      retryBackoff: const [],
      cache: SwrCache());
  final c = ProviderContainer(overrides: [
    serverTimeApiProvider.overrideWithValue(client),
    independentProbeProvider.overrideWithValue((_) async {
      probeCalls++;
      return const ProbeResult.failed();
    }),
    healthProbeProvider.overrideWithValue((_) async {
      healthCalls++;
      return const ProbeResult.failed();
    }),
    interfacePresenceProvider.overrideWithValue(() async => true),
    appConfigProvider.overrideWith(
        (ref) => AppConfigController(_Repo(cfg ?? AppConfig.defaults))),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test(
      'API errors (401, 403, 404, 409, 422, 429, 500) never touch the net state',
      () {
    fakeAsync((fa) {
      final a = ScriptedAdapter((o, n) async => ScriptedAdapter.json(
          const [401, 403, 404, 409, 422, 429, 500][n % 7],
          {'success': false, 'message': 'x', 'reference': 'AB12CD34EF'}));
      final c = _container(a);
      final monitor = c.read(connectivityProvider.notifier);
      final api = c.read(serverTimeApiProvider);
      var errors = 0;
      for (var i = 0; i < 14; i++) {
        api.get('/orders').then((_) {}, onError: (Object e) {
          errors++;
        });
      }
      fa.elapse(const Duration(minutes: 5));
      expect(errors, 14);
      expect(probeCalls + healthCalls, 0);
      expect(monitor.state, const NetState());
    });
  });

  test('a transport failure is evidence: the monitor probes (and only then)',
      () {
    fakeAsync((fa) {
      final a = ScriptedAdapter((o, n) async => throw DioException(
          requestOptions: o, type: DioExceptionType.connectionError));
      final c = _container(a);
      c.read(connectivityProvider);
      fa.elapse(const Duration(minutes: 1));
      expect(probeCalls + healthCalls, 0, reason: 'healthy start: no probes');
      c
          .read(serverTimeApiProvider)
          .get('/orders')
          .then((_) {}, onError: (Object e) => expect(e, isA<Object>()));
      fa.elapse(const Duration(seconds: 1));
      expect(probeCalls, greaterThanOrEqualTo(1));
      expect(healthCalls, greaterThanOrEqualTo(1));
    });
  });

  test('thresholds come from /app-config into the monitor', () {
    fakeAsync((fa) {
      final cfg = AppConfig.fromJson({
        'network': {'slow_after_ms': 7000, 'retry_interval_ms': 9000}
      });
      final c = _container(
          ScriptedAdapter((o, n) async => throw StateError('')),
          cfg: cfg);
      fa.flushMicrotasks();
      final m = c.read(connectivityProvider.notifier);
      fa.elapse(const Duration(seconds: 1));
      expect(m.config.slowAfter, const Duration(seconds: 7));
      expect(m.config.retryInterval, const Duration(seconds: 9));
      expect(m.config.probeSlow, const Duration(milliseconds: 2500),
          reason: 'missing keys keep the bundled default');
    });
  });

  test('Failure types used by the API client are unchanged', () {
    expect(const NetworkFailure().retryable, isTrue);
  });
}
