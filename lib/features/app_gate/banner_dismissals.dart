import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/key_value_store.dart';
import '../../core/storage/storage_providers.dart';

/// Banner ids the user closed, each with an expiry. Persisted on the device as
/// {id: expiresAtEpochMs}; an expired entry counts as not dismissed (the banner returns).
class BannerDismissals extends StateNotifier<Map<String, int>> {
  final KeyValueStore _store;
  final DateTime Function() _now;
  BannerDismissals(this._store, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const {}) {
    unawaited(_load());
  }

  Future<void> _load() async {
    final raw = await _store.read(LocalKeys.bannerDismissals);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return;
      final now = _now().millisecondsSinceEpoch;
      final loaded = <String, int>{
        for (final e in j.entries)
          if (e.value is int && (e.value as int) > now)
            e.key.toString(): e.value as int
      };
      if (mounted) state = {...loaded, ...state};
    } catch (_) {
      // corrupt entry behaves like no dismissals
    }
  }

  bool isDismissed(String id) {
    final until = state[id];
    return until != null && until > _now().millisecondsSinceEpoch;
  }

  /// Hides banner [id] for [ttl] and remembers it across launches.
  Future<void> dismiss(String id,
      {Duration ttl = const Duration(days: 3)}) async {
    final now = _now().millisecondsSinceEpoch;
    final next = <String, int>{
      for (final e in state.entries)
        if (e.value > now) e.key: e.value,
      id: now + ttl.inMilliseconds,
    };
    state = next;
    await _store.write(LocalKeys.bannerDismissals, jsonEncode(next));
  }
}

final bannerDismissalsProvider =
    StateNotifierProvider<BannerDismissals, Map<String, int>>(
        (ref) => BannerDismissals(ref.read(keyValueStoreProvider)));
