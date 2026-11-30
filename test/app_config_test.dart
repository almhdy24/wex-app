import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wex_app/app/env.dart';
import 'package:wex_app/core/design/palette.dart';
import 'package:wex_app/core/design/theme.dart';
import 'package:wex_app/core/design/theme_mode_controller.dart';
import 'package:wex_app/core/network/app_config.dart';

import 'support/harness.dart';

void main() {
  test('Env.appVersion matches pubspec', () {
    final v = RegExp(r'^version:\s*([\d.]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1);
    expect(Env.appVersion, v);
  });

  test('version compare and defaults', () {
    expect(compareVersions('1.2.0', '1.10.0'), lessThan(0));
    expect(compareVersions('2.0.0', '1.9.9'), greaterThan(0));
    expect(AppConfig.fromJson(const {}).priceLockHours, 4);
    final c = AppConfig.fromJson({
      'min_supported_version': '1.5.0',
      'price_lock_hours': 6,
      'whatsapp_number': '249912345678',
      'maintenance': {'enabled': true, 'message_ar': 'صيانة'},
      'feature_flags': {'reorder': false},
    });
    expect(c.priceLockHours, 6);
    expect(c.maintenanceEnabled, isTrue);
    expect(c.flag('reorder'), isFalse);
    expect(c.flag('unknown'), isTrue);
  });

  test('cache + ETag: 304 reuses cache; failure falls back to cache', () async {
    SharedPreferences.setMockInitialValues({});
    var n = 0;
    final a = ScriptedAdapter((o, i) async {
      n++;
      if (n == 1) {
        return ScriptedAdapter.json(200, {
          'success': true,
          'data': {'latest_version': '9.0.0', 'price_lock_hours': 5}
        }, headers: {
          'etag': ['W/"a"']
        });
      }
      if (n == 2) return ScriptedAdapter.json(304, {});
      throw DioException(
          requestOptions: o, type: DioExceptionType.connectionError);
    });
    final dio =
        Dio(BaseOptions(baseUrl: 'https://x.test', validateStatus: (_) => true))
          ..httpClientAdapter = a;
    final repo = AppConfigRepository(dio: dio);
    expect((await repo.load()).latestVersion, '9.0.0');
    expect((await repo.load()).priceLockHours, 5);
    expect(a.requests[1].headers['If-None-Match'], 'W/"a"');
    expect((await repo.load()).latestVersion, '9.0.0');
  });

  test('theme mode persists', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ThemeModeController();
    await c.set(ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModeController.prefsKey), 'dark');
    expect(
        buildWexTheme(brightness: Brightness.dark)
            .extension<WexPalette>()!
            .isDark,
        isTrue);
  });
}
