import 'dart:convert';

import '../../../core/storage/key_value_store.dart';
import 'update_policy.dart';

/// Persists [UpdateMemory] as JSON {snoozed_until: epoch ms, prompted: key}. A corrupt value
/// behaves like no memory.
class UpdateMemoryStore {
  final KeyValueStore _store;
  const UpdateMemoryStore(this._store);

  Future<UpdateMemory> load() async {
    try {
      final raw = await _store.read(LocalKeys.updatePrompt);
      if (raw == null) return const UpdateMemory();
      final j = jsonDecode(raw);
      if (j is! Map) return const UpdateMemory();
      final ms = j['snoozed_until'];
      final key = j['prompted'];
      return UpdateMemory(
        snoozedUntil:
            ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null,
        promptedKey: key is String && key.isNotEmpty ? key : null,
      );
    } catch (_) {
      return const UpdateMemory();
    }
  }

  Future<void> save(UpdateMemory m) => _store.write(
      LocalKeys.updatePrompt,
      jsonEncode({
        if (m.snoozedUntil != null)
          'snoozed_until': m.snoozedUntil!.millisecondsSinceEpoch,
        if (m.promptedKey != null) 'prompted': m.promptedKey,
      }));
}
