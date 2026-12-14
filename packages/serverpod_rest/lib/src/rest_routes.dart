import 'dart:async';

import 'package:serverpod/serverpod.dart';

/// Signature of one generated REST handler.
typedef RestHandler =
    FutureOr<Result> Function(Session session, Request request);

/// One REST method's route: HTTP [method], [path] relative to the mount
/// point (e.g. `/v1/projects/:id`), and its [handler].
class RestRouteEntry {
  /// HTTP method answered.
  final Method method;

  /// Path relative to where [RestRoutes] is mounted.
  final String path;

  /// Handles the call.
  final RestHandler handler;

  /// Creates a route entry.
  const RestRouteEntry(this.method, this.path, this.handler);
}

/// All generated REST routes, mounted on the web server in one go.
///
/// Relic rejects several separately mounted routes that share a path prefix
/// (e.g. `/api/v1/projects` and `/api/v1/live`), so every entry is added to a
/// single router mounted once with `pod.webServer.addRoute(routes, '/api')`.
class RestRoutes extends Route {
  /// The routes to register.
  final List<RestRouteEntry> entries;

  /// Creates the route set from [entries].
  RestRoutes(this.entries);

  @override
  void injectIn(RelicRouter router) {
    for (final entry in entries) {
      router.add(
        entry.method,
        entry.path,
        (request) async => entry.handler(await request.session, request),
      );
    }
  }

  /// Never called: each entry is registered with its own handler in [injectIn].
  @override
  FutureOr<Result> handleCall(Session session, Request request) =>
      throw StateError('RestRoutes dispatches through its entries.');
}
