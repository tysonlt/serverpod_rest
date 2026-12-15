import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

import '../../auth/test_auth.dart';
import '../../generated/protocol.dart';

/// Live task events, as Server-Sent Events at `/api/v1/live/events` and as a
/// send-only WebSocket at `/api/v1/live/feed`.
class LiveRest extends RestEndpoint {
  /// Message channel that task events are posted to.
  static const channel = 'task-events';

  @override
  bool get requireLogin => true;

  @override
  Set<Scope> get requiredScopes => {ExampleScopes.read};

  /// `GET /api/v1/live/events?projectId=…` — streams a [TaskEvent] for each
  /// new task, optionally only for one project.
  @Sse()
  Stream<TaskEvent> events(Session session, {UuidValue? projectId}) {
    return session.messages
        .createStream<TaskEvent>(channel)
        .where((e) => projectId == null || e.task.projectId == projectId);
  }

  /// `GET /api/v1/live/feed?projectId=…` — the same events as [events], over a
  /// WebSocket that takes no messages after the first (auth) one.
  Stream<TaskEvent> feed(Session session, {UuidValue? projectId}) =>
      events(session, projectId: projectId);
}
