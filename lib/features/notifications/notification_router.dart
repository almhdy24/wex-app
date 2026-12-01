import 'dart:convert';

/// Maps the data of a tapped push notification to ONE known customer location.
///
/// The payload only carries `type`, `order_number` and `notification_id`. Nothing else in it
/// is trusted: a `route`, `path`, `link` or `url` field is never read, so a message can not
/// send the customer anywhere but the two locations below, and never to /admin.
abstract final class NotificationRouter {
  /// Order events: open that order (needs a well-formed order number).
  static const orderTypes = {
    'order_created',
    'order_confirmed',
    'order_ready_pickup',
    'order_out_delivery',
    'order_completed',
    'order_cancelled',
    'order_expired',
    'price_lock_expiring',
    'price_lock_extended',
    'payment_proof_uploaded',
    'payment_approved',
    'payment_rejected',
  };

  /// Shop-staff events (`admin_new_order`, `admin_receipt_uploaded`, ...). The API never
  /// sends them to a customer device; if one arrives anyway the tap does nothing.
  static bool isAdminOnly(String type) {
    final t = type.trim().toLowerCase();
    return t.startsWith('admin_') || t.startsWith('staff_') || t == 'admin';
  }

  /// WEX-251201-AB12C: letters, then 1-3 hyphen groups. No slash, dot or percent can pass.
  static final _orderNumber =
      RegExp(r'^[A-Za-z]{2,6}(-[A-Za-z0-9]{1,12}){1,3}$');

  /// The location to open, or null when the tap must do nothing (no payload, or a staff event).
  static String? locationFor(Map<String, Object?>? data) {
    if (data == null || data.isEmpty) return null;
    final type = (data['type']?.toString() ?? '').trim();
    if (isAdminOnly(type)) return null;
    if (orderTypes.contains(type)) {
      final number = (data['order_number'] ?? data['orderNumber'])?.toString();
      if (number != null && _orderNumber.hasMatch(number)) {
        return '/orders/$number';
      }
    }
    return '/notifications';
  }

  /// Local (foreground) notifications carry their data as a JSON string payload.
  static String encodePayload(Map<String, Object?> data) => jsonEncode({
        for (final e in data.entries)
          if (e.value != null) e.key: e.value.toString()
      });

  /// Inverse of [encodePayload]; anything unreadable gives null (the tap then does nothing).
  static Map<String, Object?>? decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final v = jsonDecode(payload);
      return v is Map ? Map<String, Object?>.from(v) : null;
    } catch (_) {
      return null;
    }
  }
}
