import 'dart:convert';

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
  ///
  /// Sends an `ETag`; a request whose `If-None-Match` matches it gets a 304
  /// with no body.
  Future<RestResponse<Project>> get(
    Session session, {
    required UuidValue id,
    required Request request,
  }) async {
    final project = await _find(session, id);
    final etag = _etag(project);
    final headers = {'etag': etag};
    if (request.headers['if-none-match']?.contains(etag) ?? false) {
      return RestResponse.notModified(headers: headers);
    }
    return RestResponse(project, headers: headers);
  }

  /// `POST /api/v1/projects` — creates a project from the request body (201,
  /// with a `Location` header).
  @RequireScopes([ExampleScopes.write])
  Future<RestResponse<Project>> create(
    Session session, {
    @FromBody() required Project project,
  }) async {
    final created = await Project.db.insertRow(
      session,
      project.copyWith(id: null),
    );
    return RestResponse(
      created,
      headers: {'location': '/api/v1/projects/${created.id}'},
    );
  }

  /// `PATCH /api/v1/projects/:id` — renames a project. An archived project
  /// cannot be renamed: [ProjectArchivedException] (a 409 problem).
  @RequireScopes([ExampleScopes.write])
  Future<Project> update(
    Session session, {
    required UuidValue id,
    required String name,
  }) async {
    final project = await _find(session, id);
    if (project.archived) throw ProjectArchivedException(projectId: id);
    return Project.db.updateRow(session, project.copyWith(name: name));
  }

  /// `DELETE /api/v1/projects/:id` — deletes a project and its tasks (204).
  @RequireScopes([ExampleScopes.write])
  Future<void> delete(Session session, {required UuidValue id}) async {
    final project = await _find(session, id);
    await Task.db.deleteWhere(session, where: (t) => t.projectId.equals(id));
    await Project.db.deleteRow(session, project);
  }

  /// `POST /api/v1/projects/:id/archive` — marks a project archived.
  @Post('/:id/archive')
  @RequireScopes([ExampleScopes.write])
  Future<Project> archive(Session session, {required UuidValue id}) async {
    final project = await _find(session, id);
    return Project.db.updateRow(session, project.copyWith(archived: true));
  }

  /// The project [id], or a 404.
  Future<Project> _find(Session session, UuidValue id) async {
    final project = await Project.db.findById(session, id);
    if (project == null) throw RestException.notFound('Project $id not found.');
    return project;
  }

  /// A weak entity tag for [project]'s current state. A hash of its JSON is
  /// enough for an example; a real app might use a version column.
  String _etag(Project project) =>
      'W/"${jsonEncode(project.toJson()).hashCode.toRadixString(16)}"';
}
