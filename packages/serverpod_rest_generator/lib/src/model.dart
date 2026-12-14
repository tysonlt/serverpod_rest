import 'json_schema.dart';

/// The HTTP verbs a REST method can be mapped to.
enum HttpVerb {
  /// `GET`
  get,

  /// `POST`
  post,

  /// `PUT`
  put,

  /// `PATCH`
  patch,

  /// `DELETE`
  delete;

  /// Whether requests with this verb carry a JSON body.
  bool get hasBody => this == post || this == put || this == patch;
}

/// Where the value of one REST method argument comes from.
enum ParamSource {
  /// A `:name` segment of the URL path.
  path,

  /// A query string parameter.
  query,

  /// The whole JSON body (`@FromBody()`).
  body,

  /// One key of a JSON-object body.
  bodyField,

  /// The Relic `Request` itself, for headers and other request details.
  request,
}

/// One named argument of a REST method and how to bind it.
class RestParam {
  /// The Dart parameter name.
  final String name;

  /// The parameter's type as Dart source, e.g. `UuidValue` or `bool?`.
  final String typeCode;

  /// Where the value comes from.
  final ParamSource source;

  /// The Relic route parameter name (e.g. `p2`) for [ParamSource.path].
  final String? routeParam;

  /// The JSON Schema of the value, for OpenAPI.
  final JsonSchema schema;

  /// Whether the client must send it (its type is not nullable).
  final bool required;

  /// Creates a parameter binding.
  const RestParam({
    required this.name,
    required this.typeCode,
    required this.source,
    required this.schema,
    required this.required,
    this.routeParam,
  });
}

/// One public method of a resource and the route that serves it.
class RestMethod {
  /// The Dart method name.
  final String name;

  /// The HTTP verb answered.
  final HttpVerb verb;

  /// The Relic route below the mount point, e.g. `/v1/projects/:p2`.
  final String route;

  /// The method's named arguments, in declaration order.
  final List<RestParam> params;

  /// Names of the scopes from the method's `@RequireScopes`.
  final List<String?> scopes;

  /// The HTTP status of a successful call that returns a value.
  final int successStatus;

  /// Whether the method returns `Future<void>` (answered with 204).
  final bool returnsVoid;

  /// Whether the method returns a `Stream`: served as a WebSocket, or as
  /// Server-Sent Events when [isSse].
  final bool isStream;

  /// Whether the `Stream` method is annotated `@Sse()`.
  final bool isSse;

  /// For a WebSocket method that takes messages
  /// (`Stream<Out> m(Session, Stream<In> incoming)`), the type `In` of the
  /// client's messages as Dart source; otherwise `null`.
  final String? incomingTypeCode;

  /// Whether the method is served as a WebSocket.
  bool get isWebSocket => isStream && !isSse;

  /// Whether the method returns a `RestResponse<T>`, which sets its own
  /// status and headers.
  final bool customResponse;

  /// The JSON Schema of the result (or of each stream item); `null` for
  /// `Future<void>`.
  final JsonSchema? resultSchema;

  /// Whether the result type is nullable (a `null` result is a 204).
  final bool resultNullable;

  /// The JSON Schema of each incoming WebSocket message.
  final JsonSchema? incomingSchema;

  /// The method's `///` documentation.
  final String? docs;

  /// Creates a method description.
  const RestMethod({
    required this.name,
    required this.verb,
    required this.route,
    required this.params,
    required this.scopes,
    required this.successStatus,
    required this.returnsVoid,
    required this.isStream,
    this.isSse = false,
    this.incomingTypeCode,
    this.customResponse = false,
    this.resultSchema,
    this.resultNullable = false,
    this.incomingSchema,
    this.docs,
  });
}

/// One `*_rest.dart` file: its resource class and the routes it serves.
class RestResource {
  /// The `RestEndpoint` subclass name.
  final String className;

  /// Import URI of the resource file, relative to the generated file.
  final String importUri;

  /// The prefix the generated file imports the resource file with, e.g. `_r0`.
  final String prefix;

  /// The resource's folder-derived route, e.g. `/v1/projects`.
  final String route;

  /// The variable name the generated code holds the instance in.
  final String variableName;

  /// The routed methods, in declaration order.
  final List<RestMethod> methods;

  /// The class's `///` documentation.
  final String? docs;

  /// The `requireLogin` getter's value: `false` when not overridden, `null`
  /// when it cannot be evaluated statically.
  final bool? requireLogin;

  /// The scope names of the `requiredScopes` getter: empty when not
  /// overridden, `null` when it cannot be evaluated statically.
  final List<String?>? requiredScopes;

  /// Creates a resource description.
  const RestResource({
    required this.className,
    required this.importUri,
    required this.prefix,
    required this.route,
    required this.variableName,
    required this.methods,
    this.docs,
    this.requireLogin,
    this.requiredScopes,
  });
}

/// A problem in a resource file that stops generation.
class GeneratorError {
  /// The file the problem is in.
  final String file;

  /// The 1-based line, or `null` when it concerns the whole file.
  final int? line;

  /// What is wrong.
  final String message;

  /// Creates an error at [file]:[line].
  const GeneratorError(this.file, this.line, this.message);

  /// `file:line: message`, the form editors and terminals link to.
  @override
  String toString() =>
      line == null ? '$file: $message' : '$file:$line: $message';
}
