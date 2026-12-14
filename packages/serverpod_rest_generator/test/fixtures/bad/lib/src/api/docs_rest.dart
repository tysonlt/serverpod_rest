import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

/// Fixture: served at `/api/docs`, which the API docs page reserves.
class DocsRest extends RestEndpoint {
  /// Conventional `list`, so `GET /api/docs`.
  Future<List<String>> list(Session session) async => [];
}
