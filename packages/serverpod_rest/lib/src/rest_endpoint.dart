import 'package:serverpod/serverpod.dart';

/// Base class for a REST resource.
///
/// Deliberately does NOT extend Serverpod's `Endpoint`, so `serverpod generate`
/// ignores it and it never appears in the generated client. Auth getters have
/// the same meaning as on `Endpoint`.
abstract class RestEndpoint {
  /// Whether a signed-in user is required to call this resource.
  bool get requireLogin => false;

  /// Scopes the user must all hold to call this resource.
  Set<Scope> get requiredScopes => const {};

  /// Whether response JSON keeps Serverpod's `__className__` tag on each
  /// model object. Off by default, so REST callers get plain JSON.
  bool get includeClassNames => false;
}
