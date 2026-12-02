/// Standard API envelope: { success, message, data, errors, meta }.
class ApiEnvelope {
  final bool success;
  final String message;
  final Object? data;
  final Map<String, dynamic>? errors;
  final Map<String, dynamic>? meta;

  ApiEnvelope({
    required this.success,
    required this.message,
    this.data,
    this.errors,
    this.meta,
  });

  /// A 304 answer to a conditional GET: keep the copy you sent the validator for.
  factory ApiEnvelope.notModified() => ApiEnvelope(
      success: true, message: '', meta: const {'not_modified': true});

  Map<String, dynamic> toJson() => {
        'success': success,
        'message': message,
        'data': data,
        if (errors != null) 'errors': errors,
        if (meta != null) 'meta': meta,
      };

  bool get isNotModified => meta?['not_modified'] == true;

  factory ApiEnvelope.fromJson(Map<String, dynamic> json) => ApiEnvelope(
        success: json['success'] == true,
        message: (json['message'] ?? '').toString(),
        data: json['data'],
        errors: (json['errors'] is Map)
            ? Map<String, dynamic>.from(json['errors'])
            : null,
        meta: (json['meta'] is Map)
            ? Map<String, dynamic>.from(json['meta'])
            : null,
      );
}

/// Pagination meta: { page, per_page, total, total_pages }.
class PageMeta {
  final int page, perPage, total, totalPages;
  const PageMeta(
      {required this.page,
      required this.perPage,
      required this.total,
      required this.totalPages});

  factory PageMeta.fromJson(Map<String, dynamic>? m) => PageMeta(
        page: (m?['page'] ?? 1) as int,
        perPage: (m?['per_page'] ?? 20) as int,
        total: (m?['total'] ?? 0) as int,
        totalPages: (m?['total_pages'] ?? 1) as int,
      );

  bool get hasMore => page < totalPages;
}
