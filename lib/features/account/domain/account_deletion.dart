import 'dart:convert';

import '../../../data/models/user.dart';

/// Answer of DELETE /account/request-deletion.
class DeletionResult {
  final String status; // pending
  final DateTime? scheduledAt;
  final bool alreadyPending;
  const DeletionResult(this.status, this.scheduledAt, this.alreadyPending);

  factory DeletionResult.fromJson(Object? data) {
    final m = data is Map ? data : const <Object?, Object?>{};
    return DeletionResult(
      (m['status'] ?? 'pending').toString(),
      DateTime.tryParse((m['scheduled_at'] ?? '').toString()),
      m['already_pending'] == true,
    );
  }
}

abstract interface class AccountRepository {
  Future<void> sendDeletionCode();

  /// Exactly one of [code] (6 digits from the email) or [idToken] (fresh Google sign-in).
  Future<DeletionResult> requestDeletion({String? code, String? idToken});
  Future<void> cancelDeletion();

  /// GET /account/export (5 per hour on the server).
  Future<Map<String, Object?>> exportData();
}

/// The date shown to a customer whose account is waiting for deletion; null when none is pending.
DateTime? pendingDeletionDate(User? u) => u?.deletionScheduledAt;

/// Pretty JSON for the export (UTF-8 text the customer can read, save or send).
String exportToJsonText(Map<String, Object?> data) =>
    const JsonEncoder.withIndent('  ').convert(data);

const deletionCodeLength = 6;

bool isValidDeletionCode(String code) =>
    RegExp(r'^\d{6}$').hasMatch(code.trim());
