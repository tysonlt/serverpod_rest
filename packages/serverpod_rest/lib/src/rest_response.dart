/// A REST method result with its own status code and headers.
///
/// Return `Future<RestResponse<T>>` instead of `Future<T>` when a method needs
/// more than the default response, e.g. a `Location` header on a 201, an
/// `ETag`, or a 304 Not Modified:
///
/// ```dart
/// Future<RestResponse<Project>> get(Session session, {
///   required UuidValue id,
///   required Request request,
/// }) async {
///   final project = await findProject(session, id);
///   final etag = etagFor(project);
///   if (request.headers['if-none-match']?.contains(etag) ?? false) {
///     return RestResponse.notModified(headers: {'etag': etag});
///   }
///   return RestResponse(project, headers: {'etag': etag});
/// }
/// ```
class RestResponse<T> {
  /// The value sent as the JSON body; `null` sends no body.
  final T? body;

  /// The status code; `null` means the method's default (200, 201 for
  /// `create`, or 204 when there is no [body]).
  final int? status;

  /// Extra response headers, by lower-case name.
  final Map<String, String> headers;

  /// Creates a response with [body], an optional [status] and [headers].
  const RestResponse(this.body, {this.status, this.headers = const {}});

  /// A 304 Not Modified response, which never has a body.
  const RestResponse.notModified({this.headers = const {}})
    : body = null,
      status = 304;
}
