import 'package:serverpod/serverpod.dart';

/// Scopes used by the example REST resources.
abstract final class ExampleScopes {
  /// May read projects and tasks.
  static const read = Scope('read');

  /// May create and change projects and tasks.
  static const write = Scope('write');
}

/// Example-only authentication: maps fixed bearer tokens to scopes.
///
/// `reader` → {read}; `writer` → {read, write}. Any other token is rejected.
Future<AuthenticationInfo?> testAuthenticationHandler(
  Session session,
  String token,
) async {
  final scopes = switch (token) {
    'reader' => {ExampleScopes.read},
    'writer' => {ExampleScopes.read, ExampleScopes.write},
    _ => null,
  };
  if (scopes == null) return null;
  return AuthenticationInfo(token, scopes, authId: token);
}
