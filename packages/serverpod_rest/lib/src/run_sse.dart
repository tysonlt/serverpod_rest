import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';
// The one internal import in this package: Serverpod does not yet expose a
// public way to create an authenticated session. Upstream, this would become
// a public API (see docs/plan.md, "Upstream").
// ignore: implementation_imports
import 'package:serverpod/src/server/session.dart' show SessionInternalMethods;

import 'rest_endpoint.dart';
import 'rest_json.dart';
import 'rest_request.dart';
import 'run_rest.dart';

/// How often a comment line is sent to keep idle connections (and proxies) open.
const sseHeartbeatInterval = Duration(seconds: 20);

/// Runs one generated Server-Sent Events route.
///
/// Access is checked on the request's session. The stream itself runs on a
/// second session with the same authentication, because the web server closes
/// the request session as soon as this handler returns. That stream session is
/// closed when the client disconnects or the source stream ends.
///
/// Each item becomes `event: <ClassName>` plus `data: <JSON>`, encoded like
/// [runRest] responses (see [RestEndpoint.includeClassNames]).
Future<Result> runSse(
  Session session,
  Request request, {
  required RestEndpoint endpoint,
  Set<Scope> methodScopes = const {},
  required Stream<Object> Function(Session streamSession, RestRequest rest)
  open,
}) async {
  final denied = checkRestAccess(session, endpoint, methodScopes);
  if (denied != null) return denied;

  final RestRequest rest;
  try {
    rest = await RestRequest.read(session, request, readBody: false);
  } catch (error, stackTrace) {
    return restErrorResponse(session, error, stackTrace);
  }

  final streamSession = await SessionInternalMethods.createWebCallSession(
    server: session.server,
    endpoint: request.url.path,
    authenticationKey: session.authenticationKey,
  );
  final protocol = session.server.serializationManager;

  late final StreamSubscription<Object> source;
  late final Timer heartbeat;
  final output = StreamController<Uint8List>();

  /// Stops the source and heartbeat and closes the stream session, once.
  Future<void> shutDown() async {
    heartbeat.cancel();
    await source.cancel();
    await streamSession.close();
    if (!output.isClosed) await output.close();
  }

  /// Queues [text] on the response body.
  void send(String text) {
    if (!output.isClosed) output.add(utf8.encode(text));
  }

  output.onCancel = shutDown;
  send(': connected\n\n');
  heartbeat = Timer.periodic(sseHeartbeatInterval, (_) => send(': ping\n\n'));
  source = open(streamSession, rest).listen(
    (item) {
      final name = protocol.getClassNameForObject(item) ?? 'message';
      send(
        'event: $name\n'
        'data: ${encodeRestJson(item, includeClassNames: endpoint.includeClassNames)}\n\n',
      );
    },
    onError: (Object error, StackTrace stackTrace) => streamSession.log(
      'SSE source error',
      level: LogLevel.error,
      exception: error,
      stackTrace: stackTrace,
    ),
    onDone: shutDown,
  );

  return Response.ok(
    headers: Headers.build((h) => h['Cache-Control'] = ['no-cache']),
    body: Body.fromDataStream(
      output.stream,
      mimeType: const MimeType('text', 'event-stream'),
    ),
  );
}
