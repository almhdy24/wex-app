import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/network/api_client.dart';
import 'package:wex_app/core/network/api_exception.dart';
import 'package:wex_app/core/network/snapshot_reader.dart';
import 'package:wex_app/core/network/swr_cache.dart';

import 'support/harness.dart';

Map<String, Object?> _snap(Object data, {int version = 1}) => {
      'success': true,
      'message': '',
      'data': data,
      'snapshot': {'generated_at': '2026-12-02T10:00:00Z', 'version': version},
    };

/// API adapter fails with [apiStatus] (0 = timeout); /snapshots/NAME.json answers [files].
ScriptedAdapter _server(
    int apiStatus, Map<String, Object?> files, List<String> asked) {
  return ScriptedAdapter((o, n) async {
    asked.add(o.uri.toString());
    if (o.uri.path.startsWith('/snapshots/')) {
      final name = o.uri.pathSegments.last.replaceAll('.json', '');
      final f = files[name];
      return f == null
          ? ScriptedAdapter.json(404, {'success': false})
          : ScriptedAdapter.json(200, f);
    }
    if (apiStatus == 0) {
      throw DioException(
          requestOptions: o, type: DioExceptionType.receiveTimeout);
    }
    return ScriptedAdapter.json(apiStatus, {'success': false, 'message': 'x'});
  });
}

ApiClient _client(ScriptedAdapter a) {
  Dio d() => Dio(BaseOptions(
      baseUrl: 'https://example.test/api/v1', validateStatus: (_) => true))
    ..httpClientAdapter = a;
  return ApiClient(
      dio: d(),
      cache: SwrCache(),
      retryBackoff: const [],
      snapshots:
          SnapshotReader(dio: d(), base: 'https://example.test/snapshots'));
}

void main() {
  test('the base path is ${'\${origin}'}/snapshots', () {
    expect(SnapshotReader().base, endsWith('/snapshots'));
  });

  group('which file answers what', () {
    test('mapping', () {
      expect(SnapshotReader.nameFor('/categories', null), 'categories');
      expect(SnapshotReader.nameFor('/brands', null), 'brands');
      expect(SnapshotReader.nameFor('/shop', null), 'shop');
      expect(
          SnapshotReader.nameFor(
              '/products', {'sort': 'newest', 'per_page': 8, 'page': 1}),
          'products-top');
      expect(SnapshotReader.nameFor('/promotions', {'placement': 'home_hero'}),
          'home');
      expect(SnapshotReader.nameFor('/products', {'q': 'hp'}), isNull);
      expect(
          SnapshotReader.nameFor('/products', {'category': 'laptop'}), isNull);
      expect(SnapshotReader.nameFor('/products', {'page': 2}), isNull);
      expect(SnapshotReader.nameFor('/products/hp-440', null), isNull);
      expect(SnapshotReader.nameFor('/orders', null), isNull);
    });
  });

  group('fallback', () {
    for (final status in [500, 502, 503, 504, 0]) {
      test(
          'API ${status == 0 ? 'timeout' : status}: shop comes from the snapshot',
          () async {
        final asked = <String>[];
        final c = _client(_server(
            status,
            {
              'shop': _snap({'name': 'Wex'})
            },
            asked));
        DateTime? stale;
        c.onStaleServed = (t) => stale = t;
        expect((await c.get('/shop')).data, {'name': 'Wex'});
        expect(asked.last, 'https://example.test/snapshots/shop.json');
        expect(stale, DateTime.utc(2026, 12, 2, 10));
      });
    }

    test('products-top is cut to the requested page size', () async {
      final c = _client(_server(503, {
        'products-top': _snap([
          for (var i = 0; i < 12; i++) {'id': i}
        ])
      }, []));
      final env =
          await c.get('/products', query: {'sort': 'newest', 'per_page': 8});
      expect((env.data! as List).length, 8);
    });

    test('promotions come from home.json top-level promotions, by placement',
        () async {
      final c = _client(_server(503, {
        'home': {
          ..._snap([]),
          'promotions': [
            {'id': 1, 'placement': 'home_hero'},
            {'id': 2, 'placement': 'home_strip'},
          ]
        }
      }, []));
      final env =
          await c.get('/promotions', query: {'placement': 'home_strip'});
      expect(env.data, [
        {'id': 2, 'placement': 'home_strip'}
      ]);
    });

    test(
        'maintenance (503 SERVICE_UNAVAILABLE + Retry-After 60) reads the snapshot',
        () async {
      final a = ScriptedAdapter((o, n) async {
        if (o.uri.path.startsWith('/snapshots/')) {
          return ScriptedAdapter.json(200, _snap({'name': 'Wex'}));
        }
        return ScriptedAdapter.json(503, {
          'success': false,
          'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'x'}
        }, headers: {
          'retry-after': ['60']
        });
      });
      var busy = 0;
      final c = _client(a)..onRequestFailed = () => busy++;
      expect((await c.get('/shop')).data, {'name': 'Wex'});
      expect(busy, 1, reason: 'the network monitor is told once');
      expect(
          a.requests.where((r) => !r.uri.path.contains('snapshots')).length, 1,
          reason: '60 s is above the 15 s cap: no retry loop');
    });

    test('a 4xx answer never reads a snapshot', () async {
      final asked = <String>[];
      final c = _client(_server(404, {'shop': _snap(1)}, asked));
      await expectLater(c.get('/shop'), throwsA(isA<ApiException>()));
      expect(asked.where((u) => u.contains('/snapshots/')), isEmpty);
    });

    test('a wrong version, a missing file or a filtered query fails as before',
        () async {
      final c = _client(_server(503, {'shop': _snap(1, version: 2)}, []));
      await expectLater(c.get('/shop'), throwsA(isA<ApiException>()));
      await expectLater(c.get('/brands'), throwsA(isA<ApiException>()));
      await expectLater(
          c.get('/products', query: {'q': 'hp'}), throwsA(isA<ApiException>()));
    });

    test('a healthy API never touches the snapshots', () async {
      final asked = <String>[];
      final a = ScriptedAdapter((o, n) async {
        asked.add(o.uri.path);
        return ScriptedAdapter.json(200, {
          'success': true,
          'message': '',
          'data': {'n': 1}
        });
      });
      await _client(a).get('/shop');
      expect(asked.where((p) => p.contains('snapshots')), isEmpty);
    });
  });
}
