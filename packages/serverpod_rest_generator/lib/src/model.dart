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

  /// Creates a parameter binding.
  const RestParam({
    required this.name,
    required this.typeCode,
    required this.source,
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

  /// Whether the method returns a `Stream`: served as Server-Sent Events, or
  /// as a WebSocket when [incomingTypeCode] is set.
  final bool isStream;

  /// For a WebSocket method (`Stream<Out> m(Session, Stream<In> incoming)`),
  /// the type `In` of the client's messages as Dart source; otherwise `null`.
  final String? incomingTypeCode;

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
    this.incomingTypeCode,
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

  /// Creates a resource description.
  const RestResource({
    required this.className,
    required this.importUri,
    required this.prefix,
    required this.route,
    required this.variableName,
    required this.methods,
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
