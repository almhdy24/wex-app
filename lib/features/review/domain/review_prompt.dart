import 'dart:convert';

import '../../../core/storage/key_value_store.dart';

/// At most one prompt per this many days.
const reviewPromptGapDays = 90;

/// Ask for a rating only after an order was delivered, never twice within [reviewPromptGapDays],
/// and only when there is somewhere to send the customer (a store link).
bool shouldAskForReview({
  required bool orderDelivered,
  required bool hasStoreLink,
  required DateTime now,
  DateTime? lastPromptedAt,
}) {
  if (!orderDelivered || !hasStoreLink) return false;
  if (lastPromptedAt == null) return true;
  return now.difference(lastPromptedAt) >=
      const Duration(days: reviewPromptGapDays);
}

/// When the prompt was last shown (device only).
class ReviewPromptStore {
  final KeyValueStore _kv;
  const ReviewPromptStore(this._kv);

  Future<DateTime?> lastPromptedAt() async {
    final raw = await _kv.read(LocalKeys.reviewPrompt);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      return m is Map ? DateTime.tryParse('${m['last_at']}') : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> markPrompted(DateTime at) => _kv.write(LocalKeys.reviewPrompt,
      jsonEncode({'last_at': at.toUtc().toIso8601String()}));
}

/// The store page for the review, from /app-config (`store_url`) or the build define.
String? reviewLink({required String configUrl, required String buildUrl}) {
  for (final u in [configUrl, buildUrl]) {
    final t = u.trim();
    if (t.startsWith('https://') || t.startsWith('market://')) return t;
  }
  return null;
}
