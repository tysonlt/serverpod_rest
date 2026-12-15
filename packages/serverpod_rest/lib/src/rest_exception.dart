import 'rest_schema.dart';

/// Ends a REST call with a specific HTTP [statusCode] and [message].
///
/// Sent as an RFC 9457 problem (`application/problem+json`): [message] is its
/// `detail`, [param] its `param` member and [errors] its `errors` member.
class RestException implements Exception {
  /// HTTP status code to return, e.g. 404.
  final int statusCode;

  /// Human-readable explanation, sent as the problem's `detail`.
  final String message;

  /// The Dart parameter that was missing or invalid, if any.
  final String? param;

  /// Where a request body does not match its schema, if that is the problem.
  final List<RestFieldError> errors;

  /// Creates an exception that becomes a [statusCode] response.
  const RestException(
    this.statusCode,
    this.message, {
    this.param,
    this.errors = const [],
  });

  /// A 400 Bad Request with [message], optionally naming the bad [param] or
  /// listing body [errors].
  const RestException.badRequest(
    String message, {
    String? param,
    List<RestFieldError> errors = const [],
  }) : this(400, message, param: param, errors: errors);

  /// A 404 Not Found with [message].
  const RestException.notFound(String message) : this(404, message);

  @override
  String toString() => 'RestException($statusCode): $message';
}
