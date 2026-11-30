import '../errors/failure.dart';

/// Thrown by [ApiClient] for every failed call. Carries the typed [Failure];
/// [message], [errors] and [statusCode] stay for existing call sites.
class ApiException implements Exception {
  final Failure failure;
  const ApiException(this.failure);

  String get message => failure.message;
  Map<String, String> get errors => failure.fieldErrors;
  int? get statusCode => failure.statusCode;
  String? fieldError(String field) => failure.fieldError(field);

  @override
  String toString() => 'ApiException($failure)';
}

/// Normalises anything thrown by a repository call into a [Failure].
Failure failureOf(Object error) {
  if (error is ApiException) return error.failure;
  if (error is Failure) return error;
  return UnknownFailure(newReference());
}
