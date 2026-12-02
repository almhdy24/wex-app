import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../data/models/product.dart';
import '../data/api_compare_repository.dart';
import '../domain/compare_repository.dart';
import '../domain/compare_table.dart';

const compareMax = 3;

enum CompareToggle { added, removed, full, unsupported }

/// Only laptops are compared (the table is built from laptop specs). The product `type` the API
/// sends on every item and detail decides.
bool isComparable(ProductListItem p) => p.type == 'laptop';

/// The products picked for comparison (max 3), kept on the device.
class CompareController extends StateNotifier<List<ProductListItem>> {
  final KeyValueStore _kv;
  CompareController(this._kv) : super(const []) {
    _restore();
  }

  Future<void> _restore() async {
    final raw = await _kv.read(LocalKeys.compare);
    if (raw == null) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List || !mounted) return;
      state = [
        for (final e in list.take(compareMax))
          if (e is Map) ProductListItem.fromJson(Map<String, Object?>.from(e))
      ].where(isComparable).toList();
    } catch (_) {}
  }

  bool contains(int id) => state.any((p) => p.id == id);

  CompareToggle toggle(ProductListItem p) {
    if (!isComparable(p)) return CompareToggle.unsupported;
    if (contains(p.id)) {
      state = state.where((e) => e.id != p.id).toList();
      _save();
      return CompareToggle.removed;
    }
    if (state.length >= compareMax) return CompareToggle.full;
    state = [...state, p];
    _save();
    return CompareToggle.added;
  }

  void remove(int id) {
    state = state.where((e) => e.id != id).toList();
    _save();
  }

  /// Drops ids that no longer exist (deleted / unavailable); nothing is shown to the user.
  void removeAll(Iterable<int> ids) {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    state = state.where((e) => !drop.contains(e.id)).toList();
    _save();
  }

  void clear() {
    state = const [];
    _save();
  }

  void _save() => state.isEmpty
      ? _kv.remove(LocalKeys.compare)
      : _kv.write(
          LocalKeys.compare, jsonEncode([for (final p in state) p.toJson()]));
}

final compareControllerProvider =
    StateNotifierProvider<CompareController, List<ProductListItem>>((ref) {
  // Rebuilt on sign-in/sign-out: signing out clears the stored list, the new state reads it.
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return CompareController(ref.read(keyValueStoreProvider));
});

final compareRepositoryProvider = Provider<CompareRepository>(
    (ref) => ApiCompareRepository(ref.read(serverTimeApiProvider)));

/// Key = comma separated ids so equal selections share one cached request. The API leaves
/// deleted or unavailable ids out of the answer; they are dropped from the stored selection
/// without any message and the rest is compared.
final compareTableProvider =
    FutureProvider.autoDispose.family<CompareTable, String>((ref, ids) async {
  final list = [for (final s in ids.split(',')) int.parse(s)];
  final table = await ref.read(compareRepositoryProvider).fetch(list);
  final back = {for (final p in table.products) p.item.id};
  final gone = [
    for (final id in list)
      if (!back.contains(id)) id
  ];
  if (gone.isNotEmpty) {
    ref.read(compareControllerProvider.notifier).removeAll(gone);
  }
  return table;
});
