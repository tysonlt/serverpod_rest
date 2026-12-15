import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

import '../../../../auth/test_auth.dart';
import '../../../../generated/protocol.dart';
import '../../live_rest.dart';

/// Tasks nested under a project.
///
/// Served at `/api/v1/projects/:projectId/tasks`; `projectId` comes from the
/// `[projectId]` folder name.
class TasksRest extends RestEndpoint {
  @override
  bool get requireLogin => true;

  @override
  Set<Scope> get requiredScopes => {ExampleScopes.read};

  /// `GET …/tasks?priority=high` — the project's tasks, optionally by
  /// priority; 404 when there is no such project.
  Future<List<Task>> list(
    Session session, {
    required UuidValue projectId,
    TaskPriority? priority,
  }) async {
    await _project(session, projectId);
    return Task.db.find(
      session,
      where: (t) =>
          t.projectId.equals(projectId) &
          (priority == null ? Constant.bool(true) : t.priority.equals(priority)),
      orderBy: (t) => t.title,
    );
  }

  /// `GET …/tasks/:id` — one task of the project, or 404.
  Future<Task> get(
    Session session, {
    required UuidValue projectId,
    required UuidValue id,
  }) async {
    final task = await Task.db.findFirstRow(
      session,
      where: (t) => t.id.equals(id) & t.projectId.equals(projectId),
    );
    if (task == null) throw RestException.notFound('Task $id not found.');
    return task;
  }

  /// `POST …/tasks` with `{"title": …, "priority": …, "dueAt": …}` (201).
  ///
  /// Shows body fields bound to individual named params, and posts a
  /// [TaskEvent] to the live stream.
  @RequireScopes([ExampleScopes.write])
  Future<Task> create(
    Session session, {
    required UuidValue projectId,
    required String title,
    TaskPriority? priority,
    DateTime? dueAt,
  }) async {
    await _project(session, projectId);
    final task = await Task.db.insertRow(
      session,
      Task(
        projectId: projectId,
        title: title,
        priority: priority ?? TaskPriority.normal,
        dueAt: dueAt,
      ),
    );
    await session.messages.postMessage(
      LiveRest.channel,
      TaskEvent(occurredAt: DateTime.now(), task: task),
    );
    return task;
  }

  /// The project [projectId], or a 404.
  Future<Project> _project(Session session, UuidValue projectId) async {
    final project = await Project.db.findById(session, projectId);
    if (project == null) {
      throw RestException.notFound('Project $projectId not found.');
    }
    return project;
  }
}
