import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

import '../../auth/test_auth.dart';
import '../../generated/protocol.dart';

/// Projects: full CRUD plus a custom archive action.
///
/// Served at `/api/v1/projects`. Reading needs `read`; changes need `write`.
class ProjectsRest extends RestEndpoint {
  @override
  bool get requireLogin => true;

  @override
  Set<Scope> get requiredScopes => {ExampleScopes.read};

  /// `GET /api/v1/projects?archived=false` — all projects, optionally filtered.
  Future<List<Project>> list(Session session, {bool? archived}) {
    return Project.db.find(
      session,
      where: archived == null ? null : (t) => t.archived.equals(archived),
      orderBy: (t) => t.name,
    );
  }

  /// `GET /api/v1/projects/:id` — one project, or 404.
  Future<Project> get(Session session, {required UuidValue id}) async {
    final project = await Project.db.findById(session, id);
    if (project == null) throw RestException.notFound('Project $id not found.');
    return project;
  }

  /// `POST /api/v1/projects` — creates a project from the request body (201).
  @RequireScopes([ExampleScopes.write])
  Future<Project> create(Session session, {@FromBody() required Project project}) {
    return Project.db.insertRow(session, project.copyWith(id: null));
  }

  /// `PATCH /api/v1/projects/:id` — renames a project. An archived project
  /// cannot be renamed: [ProjectArchivedException] (a 400 problem).
  @RequireScopes([ExampleScopes.write])
  Future<Project> update(
    Session session, {
    required UuidValue id,
    required String name,
  }) async {
    final project = await get(session, id: id);
    if (project.archived) throw ProjectArchivedException(projectId: id);
    return Project.db.updateRow(session, project.copyWith(name: name));
  }

  /// `DELETE /api/v1/projects/:id` — deletes a project and its tasks (204).
  @RequireScopes([ExampleScopes.write])
  Future<void> delete(Session session, {required UuidValue id}) async {
    final project = await get(session, id: id);
    await Task.db.deleteWhere(session, where: (t) => t.projectId.equals(id));
    await Project.db.deleteRow(session, project);
  }

  /// `POST /api/v1/projects/:id/archive` — marks a project archived.
  @Post('/:id/archive')
  @RequireScopes([ExampleScopes.write])
  Future<Project> archive(Session session, {required UuidValue id}) async {
    final project = await get(session, id: id);
    return Project.db.updateRow(session, project.copyWith(archived: true));
  }
}
