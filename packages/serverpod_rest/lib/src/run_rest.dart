import 'dart:convert';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'rest_endpoint.dart';
import 'rest_exception.dart';
import 'rest_json.dart';
import 'rest_problem.dart';
import 'rest_request.dart';
import 'rest_response.dart';
import 'rest_schema.dart';

/// Runs one generated REST route: auth check, argument decoding, the call
/// itself, and turning the result or error into an HTTP response.
///
/// [call] receives the decoded [RestRequest] and returns the method's result.
/// A `null` result (from a `void` method) becomes 204 No Content; anything
/// else is encoded with [encodeRestJson] and sent with [successStatus]. A
/// [RestResponse] result supplies its own status and headers.
/// [methodScopes] come from the method's `@RequireScopes`. A JSON body is
/// checked against [bodySchema] first, so a mismatch is a 400 that lists
/// each bad field.
Future<Result> runRest(
  Session session,
  Request request, {
  required RestEndpoint endpoint,
  Set<Scope> methodScopes = const {},
  required bool readBody,
  RestSchema? bodySchema,
  required int successStatus,
  required Future<Object?> Function(RestRequest rest) call,
}) async {
  final denied = checkRestAccess(session, endpoint, methodScopes);
  if (denied != null) return denied;

  try {
    final rest = await RestRequest.read(
      session,
      request,
      readBody: readBody,
      bodySchema: bodySchema,
    );
    final result = await call(rest);
    final response = result is RestResponse ? result : RestResponse(result);
    final body = response.body;
    return Response(
      response.status ?? (body == null ? HttpStatus.noContent : successStatus),
      headers: Headers.build((headers) {
        for (final MapEntry(:key, :value) in response.headers.entries) {
          headers[key] = [value];
        }
      }),
      body: body == null
          ? null
          : Body.fromString(
              encodeRestJson(
                body,
                includeClassNames: endpoint.includeClassNames,
              ),
              mimeType: MimeType.json,
            ),
    );
  } catch (error, stackTrace) {
    return restErrorResponse(session, error, stackTrace);
  }
}

/// Applies [endpoint]'s `requireLogin` / `requiredScopes`, plus the method's
/// [methodScopes], to [session].
///
/// Returns a 401 or 403 response when access is denied, otherwise `null`.
/// Uses the same check as Serverpod's RPC endpoint dispatch.
Response? checkRestAccess(
  Session session,
  RestEndpoint endpoint, [
  Set<Scope> methodScopes = const {},
]) {
  return switch (restAccessFailure(session, endpoint, methodScopes)) {
    null => null,
    AuthenticationFailureReason.unauthenticated => restProblem(
      HttpStatus.unauthorized,
      detail: 'Not authenticated.',
    ),
    AuthenticationFailureReason.insufficientAccess => restProblem(
      HttpStatus.forbidden,
      detail: 'Insufficient access.',
    ),
  };
}

/// Why [session] may not call [endpoint] with the method's [methodScopes], or
/// `null` when it may. Uses the same check as Serverpod's RPC endpoint dispatch.
AuthenticationFailureReason? restAccessFailure(
  Session session,
  RestEndpoint endpoint, [
  Set<Scope> methodScopes = const {},
]) => EndpointDispatch.canUserAccessEndpoint(
  session.authenticated,
  endpoint.requireLogin,
  {...endpoint.requiredScopes, ...methodScopes},
);

/// Maps an error thrown by a REST call to an RFC 9457 problem response.
///
/// - [RestException] → its status, with its message as `detail`, `param`,
///   and its body `errors` (each a JSON `pointer` and a `detail`).
/// - `SerializableException` → 409 Conflict, with the exception's class name
///   as `exception` and its fields as `data`. The request was valid, but the
///   method refused it (e.g. a change to an archived record).
/// - Anything else → 500 with no detail, logged on [session].
Response restErrorResponse(
  Session session,
  Object error,
  StackTrace stackTrace,
) {
  switch (error) {
    case RestException():
      return restProblem(
        error.statusCode,
        detail: error.message,
        param: error.param,
        extensions: {
          if (error.errors.isNotEmpty)
            'errors': [for (final e in error.errors) e.toJson()],
        },
      );
    case SerializableException():
      return restProblem(
        HttpStatus.conflict,
        extensions: {
          'exception': session.server.serializationManager
              .getClassNameForObject(error),
          'data': jsonDecode(encodeRestJson(error, includeClassNames: false)),
        },
      );
    default:
      session.log(
        'REST call failed',
        level: LogLevel.error,
        exception: error,
        stackTrace: stackTrace,
      );
      return restProblem(HttpStatus.internalServerError);
  }
}
