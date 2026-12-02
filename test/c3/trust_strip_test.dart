import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/app/providers.dart';
import 'package:wex_app/core/auth/auth_controller.dart';
import 'package:wex_app/core/network/app_config.dart';
import 'package:wex_app/core/storage/key_value_store.dart';
import 'package:wex_app/core/storage/storage_providers.dart';
import 'package:wex_app/features/app_gate/app_config_controller.dart';
import 'package:wex_app/features/home/trust_strip.dart';

import '../support/harness.dart';

class _ConfigRepo extends AppConfigRepository {
  final AppConfig config;
  _ConfigRepo(this.config);
  @override
  Future<AppConfig> cached() async => config;
  @override
  Future<AppConfig> load() async => config;
}

const _api = [
  TrustPoint('عاين الجهاز عند الاستلام', '', 'shield-check', 'returns'),
  TrustPoint('ادفع بالتحويل البنكي', 'يُؤكَّد بعد التحقق من الإشعار',
      'landmark', 'terms'),
  TrustPoint(
      'استلام من المحل أو توصيل', 'مول أمدرمان، الشهداء', 'truck', 'delivery'),
];

Future<List<String>> _pump(WidgetTester t, AppConfig cfg,
    {double w = 360, double scale = 1.0}) async {
  t.view.physicalSize = Size(w, 800);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  final opened = <String>[];
  await pumpScreen(t, Scaffold(body: TrustStrip(onOpen: opened.add)),
      overrides: [
        authControllerProvider.overrideWith((ref) => FakeAuth()),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        appConfigProvider
            .overrideWith((ref) => AppConfigController(_ConfigRepo(cfg))),
      ]);
  await t.pump(const Duration(milliseconds: 100));
  return opened;
}

Finder _cell(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(InkWell));

void main() {
  const cfg = AppConfig(trustPoints: _api, policyUrls: {
    'returns': '/returns',
    'terms': '/terms',
    'delivery': '/delivery'
  });

  testWidgets('three cells of equal height, equal width, titles on one line',
      (t) async {
    await _pump(t, cfg);
    final cells = [for (final p in _api) t.getRect(_cell(p.title))];
    expect(cells[0].height, cells[1].height);
    expect(cells[1].height, cells[2].height);
    expect(cells[0].width, closeTo(cells[1].width, 1));
    expect(cells[1].width, closeTo(cells[2].width, 1));
    for (var i = 0; i < 3; i++) {
      final title = t.getRect(find.text(_api[i].title));
      // one line: no taller than a single 12 sp line (16 dp), inside its cell
      expect(title.height, lessThanOrEqualTo(16.5), reason: _api[i].title);
      expect(title.left, greaterThanOrEqualTo(cells[i].left));
      expect(title.right, lessThanOrEqualTo(cells[i].right));
      final w = t.widget<Text>(find.text(_api[i].title));
      expect(w.maxLines, 1);
      expect(w.overflow, isNot(TextOverflow.ellipsis));
    }
  });

  testWidgets('no subtitles and no address inside the strip', (t) async {
    await _pump(t, cfg);
    expect(find.text('يُؤكَّد بعد التحقق من الإشعار'), findsNothing);
    expect(find.text('مول أمدرمان، الشهداء'), findsNothing);
  });

  testWidgets('still one line at 320 dp and 1.3x text', (t) async {
    await _pump(t, cfg, w: 320, scale: 1.3);
    final heights = {
      for (final p in _api) t.getSize(find.text(p.title)).height
    };
    expect(heights.length, 1);
    expect(heights.single, lessThanOrEqualTo(16 * 1.3 + 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('each cell opens its policy page', (t) async {
    final opened = await _pump(t, cfg);
    for (final p in _api) {
      await t.tap(find.text(p.title));
    }
    expect(opened, ['/policy/returns', '/policy/terms', '/policy/delivery']);
  });

  testWidgets('without API points nothing renders and no gap is left',
      (t) async {
    await _pump(t, const AppConfig());
    expect(find.text('عاين الجهاز عند الاستلام'), findsNothing);
    expect(find.text('الدفع بالتحويل البنكي'), findsNothing);
    expect(find.text('استلام من المحل أو توصيل'), findsNothing);
    expect(find.byType(InkWell), findsNothing);
    expect(t.getSize(find.byType(TrustStrip)), Size.zero);
  });

  test('inactive points are dropped by the parser', () {
    final c = AppConfig.fromJson({
      'trust_points': [
        {'icon': 'truck', 'title': 'a', 'active': false},
        {'icon': 'truck', 'title': 'b', 'active': true},
      ]
    });
    expect(c.trustPoints.map((p) => p.title), ['b']);
  });
}
