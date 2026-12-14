import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

/// Fixture: a resource nested under a `[itemId]` folder.
class NotesRest extends RestEndpoint {
  /// The item's notes.
  Future<List<String>> list(
    Session session, {
    required UuidValue itemId,
  }) async => [];
}
