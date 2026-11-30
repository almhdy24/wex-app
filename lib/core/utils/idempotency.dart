import 'dart:convert';
import 'dart:math';

/// Stable idempotency key for a checkout payload (web idempotencyKeyFor parity):
/// same payload + same [nonce] → same key, so a retry replays the first order instead of creating
/// a second one. Without a nonce every call gets a fresh random key.
String idempotencyKeyFor(Object payload, {String? nonce}) {
  final json = jsonEncode(payload);
  var hash = 0x811c9dc5;
  for (final c in json.codeUnits) {
    hash ^= c;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  final tail = nonce != null && nonce.isNotEmpty
      ? nonce.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')
      : Random().nextInt(0x7FFFFFFF).toRadixString(16);
  return 'wex-${hash.toRadixString(16)}-$tail';
}
