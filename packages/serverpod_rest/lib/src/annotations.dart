import 'package:serverpod/serverpod.dart' show Scope;

/// Base for the HTTP verb annotations that map a [RestEndpoint] method to a route.
///
/// [path] is relative to the resource's folder-derived path and uses Relic's
/// `:name` syntax for path params, e.g. `'/:id/archive'`.
abstract class RestRoute {
  /// Route path relative to the resource, e.g. `'/'` or `'/:id/archive'`.
  final String path;

  /// Creates a route annotation for [path].
  const RestRoute(this.path);
}

/// Maps a method to `GET <resource><path>`.
///
/// Methods returning a `Stream` need no annotation: they are served at
/// `GET <resource>/<method-name>`, as Server-Sent Events, or as a WebSocket
/// when they also take a positional `Stream<In>` after their `Session`
/// (see `runWebSocket`). Use `@Get` only to serve one at another path.
class Get extends RestRoute {
  /// Creates a GET route annotation.
  const Get([super.path = '/']);
}

/// Maps a method to `POST <resource><path>`.
class Post extends RestRoute {
  /// Creates a POST route annotation.
  const Post([super.path = '/']);
}

/// Maps a method to `PUT <resource><path>`.
class Put extends RestRoute {
  /// Creates a PUT route annotation.
  const Put([super.path = '/']);
}

/// Maps a method to `PATCH <resource><path>`.
class Patch extends RestRoute {
  /// Creates a PATCH route annotation.
  const Patch([super.path = '/']);
}

/// Maps a method to `DELETE <resource><path>`.
class Delete extends RestRoute {
  /// Creates a DELETE route annotation.
  const Delete([super.path = '/']);
}

/// Marks the one parameter that receives the whole JSON request body.
class FromBody {
  /// Creates a body annotation.
  const FromBody();
}

/// Extra scopes a single method requires, on top of the resource's
/// `requiredScopes`. Can only tighten access, never loosen it.
class RequireScopes {
  /// The additional scopes the user must all hold.
  final List<Scope> scopes;

  /// Creates a per-method scope requirement.
  const RequireScopes(this.scopes);
}
