import 'dart:async';
import 'dart:convert';

import 'package:serverpod/serverpod.dart';
// The one internal import in this package: Serverpod does not yet expose a
// public way to create an authenticated session. Upstream, this would become
// a public API (see docs/plan.md, "Upstream").
// ignore: implementation_imports
import 'package:serverpod/src/server/session.dart' show SessionInternalMethods;

import 'rest_endpoint.dart';
import 'rest_exception.dart';
import 'rest_json.dart';
import 'rest_request.dart';
import 'run_rest.dart';

/// How long a new socket may take to send its authentication message.
const webSocketAuthTimeout = Duration(seconds: 10);

/// WebSocket close codes sent by [runWebSocket].
///
/// Servers may only send 1000 or an application code in 3000–4999 (the
/// `web_socket` package Relic uses enforces this), so failures use 4xxx codes
/// that mirror the matching HTTP status.
abstract final class RestCloseCode {
  /// The source stream ended.
  static const normal = 1000;

  /// A message was not valid JSON for the expected type, a path or query
  /// parameter was invalid, or the method threw a 400 [RestException].
  static const badRequest = 4400;

  /// No valid authentication message arrived in time, or login is required.
  static const unauthenticated = 4401;

  /// The user lacks a required scope.
  static const forbidden = 4403;

  /// The client sent a binary message; only JSON text is accepted.
  static const unsupportedData = 4415;

  /// The method failed unexpectedly (logged on the session).
  static const internalError = 4500;
}

/// Runs one generated WebSocket route.
///
/// Browsers cannot set headers on a WebSocket handshake, so the client
/// authenticates with its first message, the same way Serverpod's own
/// streaming methods do:
///
/// ```json
/// {"token": "<auth key>"}
/// ```
///
/// (`{}` for a resource that needs no login). The server then opens a session
/// with that key, applies [endpoint]'s `requireLogin` / `requiredScopes` plus
/// [methodScopes], and calls [open] with the decoded path and query params and
/// the stream of later messages, each decoded as [In]. Every item [open]'s
/// stream emits is sent as one JSON text message, encoded like [runRest]
/// responses. Failures close the socket with a [RestCloseCode].
///
/// A method that takes no messages is served with `In` set to `Never` and
/// [receivesMessages] false; any message after the first then closes the
/// socket with [RestCloseCode.badRequest].
///
/// Invalid path or query params close the socket with
/// [RestCloseCode.badRequest] once the client has authenticated. Any `Origin`
/// is accepted, because authentication never relies on cookies.
Future<Result> runWebSocket<In>(
  Session session,
  Request request, {
  required RestEndpoint endpoint,
  Set<Scope> methodScopes = const {},
  bool receivesMessages = true,
  required Stream<Object> Function(
    Session socketSession,
    RestRequest rest,
    Stream<In> incoming,
  )
  open,
}) async {
  final RestRequest rest;
  try {
    rest = await RestRequest.read(session, request, readBody: false);
  } catch (error, stackTrace) {
    return restErrorResponse(session, error, stackTrace);
  }
  return WebSocketUpgrade(
    allowAnyOrigin: true,
    (socket) => _RestWebSocket<In>(
      server: session.server,
      socket: socket,
      path: request.url.path,
      endpoint: endpoint,
      methodScopes: methodScopes,
      receivesMessages: receivesMessages,
      rest: rest,
      open: open,
    ).serve(),
  );
}

/// One open REST WebSocket connection, from authentication to close.
class _RestWebSocket<In> {
  /// The Serverpod server, for sessions, config and deserialization.
  final Server server;

  /// The upgraded connection.
  final RelicWebSocket socket;

  /// The request path, recorded as the session's endpoint.
  final String path;

  /// The resource whose method is served.
  final RestEndpoint endpoint;

  /// Extra scopes from the method's `@RequireScopes`.
  final Set<Scope> methodScopes;

  /// Whether the method takes messages after the first; see [runWebSocket].
  final bool receivesMessages;

  /// The upgrade request's path and query params.
  final RestRequest rest;

  /// Calls the resource method; see [runWebSocket].
  final Stream<Object> Function(Session, RestRequest, Stream<In>) open;

  /// Decoded client messages after the first, passed to the method.
  final _incoming = StreamController<In>();

  /// The authenticated session, once the first message has arrived.
  Session? _session;

  /// The subscription to the method's output stream.
  StreamSubscription<Object>? _output;

  /// Whether [_close] has run.
  bool _closed = false;

  /// Creates the connection handler for [socket].
  _RestWebSocket({
    required this.server,
    required this.socket,
    required this.path,
    required this.endpoint,
    required this.methodScopes,
    required this.receivesMessages,
    required this.rest,
    required this.open,
  });

  /// Handles the connection's messages one at a time until it closes.
  Future<void> serve() async {
    socket.pingInterval = server.serverpod.config.websocketPingInterval;
    final authTimeout = Timer(
      webSocketAuthTimeout,
      () => _close(
        RestCloseCode.unauthenticated,
        'No authentication message received.',
      ),
    );
    try {
      await for (final event in socket.events) {
        if (_closed) break;
        switch (event) {
          case TextDataReceived(:final text) when _session == null:
            authTimeout.cancel();
            await _start(text);
          case TextDataReceived(:final text):
            _receive(text);
          case BinaryDataReceived():
            await _close(
              RestCloseCode.unsupportedData,
              'Only JSON text messages are supported.',
            );
          case CloseReceived():
            return;
        }
      }
    } finally {
      authTimeout.cancel();
      await _close(RestCloseCode.normal, '');
    }
  }

  /// Authenticates with the first message [text], checks access, and starts
  /// the method's output stream.
  Future<void> _start(String text) async {
    final String? token;
    try {
      final message = jsonDecode(text);
      if (message is! Map<String, dynamic> ||
          message['token'] is! String? ||
          message.keys.any((key) => key != 'token')) {
        throw const FormatException();
      }
      token = message['token'] as String?;
    } on FormatException {
      await _close(
        RestCloseCode.unauthenticated,
        'The first message must be {"token": "<auth key>"}.',
      );
      return;
    }

    final session = await SessionInternalMethods.createWebCallSession(
      server: server,
      endpoint: path,
      authenticationKey: token,
    );
    _session = session;
    switch (restAccessFailure(session, endpoint, methodScopes)) {
      case AuthenticationFailureReason.unauthenticated:
        await _close(RestCloseCode.unauthenticated, 'Not authenticated.');
        return;
      case AuthenticationFailureReason.insufficientAccess:
        await _close(RestCloseCode.forbidden, 'Insufficient access.');
        return;
      case null:
        break;
    }

    try {
      _output = open(session, rest, _incoming.stream).listen(
        (item) => socket.trySendText(
          encodeRestJson(item, includeClassNames: endpoint.includeClassNames),
        ),
        onError: (Object error, StackTrace stackTrace) =>
            _fail(session, error, stackTrace),
        onDone: () => _close(RestCloseCode.normal, 'Stream ended.'),
      );
    } catch (error, stackTrace) {
      await _fail(session, error, stackTrace);
    }
  }

  /// Decodes a later message as [In] and passes it to the method.
  void _receive(String text) {
    if (!receivesMessages) {
      _close(RestCloseCode.badRequest, 'This socket takes no messages.');
      return;
    }
    final In value;
    try {
      value = server.serializationManager.deserialize<In>(jsonDecode(text));
    } catch (_) {
      _close(RestCloseCode.badRequest, 'Invalid message.');
      return;
    }
    _incoming.add(value);
  }

  /// Closes the socket for [error]: a [RestException] with its message,
  /// anything else as an internal error, logged on [session].
  Future<void> _fail(Session session, Object error, StackTrace stackTrace) {
    if (error is RestException) {
      final code = switch (error.statusCode) {
        401 => RestCloseCode.unauthenticated,
        403 => RestCloseCode.forbidden,
        _ => RestCloseCode.badRequest,
      };
      return _close(code, error.message);
    }
    session.log(
      'REST WebSocket failed',
      level: LogLevel.error,
      exception: error,
      stackTrace: stackTrace,
    );
    return _close(RestCloseCode.internalError, 'Internal error.');
  }

  /// Stops the method's stream, ends the incoming messages, closes the
  /// session and the socket with [code] and [reason]. Runs once.
  Future<void> _close(int code, String reason) async {
    if (_closed) return;
    _closed = true;
    try {
      await socket.tryClose(code, _closeReason(reason));
    } finally {
      await _output?.cancel();
      await _incoming.close();
      await _session?.close();
    }
  }
}

/// [reason] cut to fit a close frame, which allows 123 bytes of UTF-8.
String _closeReason(String reason) {
  var result = reason;
  while (utf8.encode(result).length > 123) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}
