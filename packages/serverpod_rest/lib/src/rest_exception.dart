/// Ends a REST call with a specific HTTP [statusCode] and [message].
///
/// Sent as an RFC 9457 problem (`application/problem+json`): [message] is its
/// `detail` and [param] its `param` member.
class RestException implements Exception {
  /// HTTP status code to return, e.g. 404.
  final int statusCode;

  /// Human-readable explanation, sent as the problem's `detail`.
  final String message;

  /// The Dart parameter that was missing or invalid, if any.
  final String? param;

  /// Creates an exception that becomes a [statusCode] response.
  const RestException(this.statusCode, this.message, {this.param});

  /// A 400 Bad Request with [message], optionally naming the bad [param].
  const RestException.badRequest(String message, {String? param})
    : this(400, message, param: param);

  /// A 404 Not Found with [message].
  const RestException.notFound(String message) : this(404, message);

  @override
  String toString() => 'RestException($statusCode): $message';
}
