import 'dart:async';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light / dark / follow-system, persisted locally. Defaults to following the system.
class ThemeModeController extends StateNotifier<ThemeMode> {
  static const prefsKey = 'wex_theme_mode';
  final Future<SharedPreferences> Function() _prefs;

  ThemeModeController({Future<SharedPreferences> Function()? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance,
        super(ThemeMode.system) {
    unawaited(_load());
  }

  Future<void> _load() async {
    final saved = (await _prefs()).getString(prefsKey);
    if (!mounted) return;
    state = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await (await _prefs()).setString(prefsKey, mode.name);
  }
}
