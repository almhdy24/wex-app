import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/image_variants.dart';
import '../storage/key_value_store.dart';
import '../storage/storage_providers.dart';

/// "توفير البيانات": persisted on the device. While on, images use the smallest variant the API
/// has ([ImageRef.dataSaver]) and nothing is prefetched ([allowsPrefetch]).
class DataSaverController extends StateNotifier<bool> {
  final KeyValueStore _store;

  DataSaverController(this._store) : super(false) {
    unawaited(_load());
  }

  Future<void> _load() async {
    final saved = await _store.read(LocalKeys.dataSaver);
    if (!mounted) return;
    _apply(saved == '1');
  }

  Future<void> set(bool on) async {
    _apply(on);
    await _store.write(LocalKeys.dataSaver, on ? '1' : '0');
  }

  void _apply(bool on) {
    ImageRef.dataSaver = on;
    state = on;
  }

  /// Callers that warm the image cache ahead of time must check this first.
  bool get allowsPrefetch => !state;
}

final dataSaverProvider = StateNotifierProvider<DataSaverController, bool>(
    (ref) => DataSaverController(ref.read(keyValueStoreProvider)));
