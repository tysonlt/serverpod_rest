import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

/// Item sizes; declared here to test types from the resource file itself.
enum Size {
  /// Small.
  small,

  /// Large.
  large,
}

/// Fixture: one of every kind of route the generator emits.
class ItemsRest extends RestEndpoint {
  /// Conventional `list` with query params.
  Future<List<String>> list(Session session, {Size? size, int? limit}) async =>
      [];

  /// Conventional `get`, reading the request and setting its own response.
  Future<RestResponse<String>> get(
    Session session, {
    required UuidValue id,
    required Request request,
  }) async => RestResponse('', headers: {'etag': '"1"'});

  /// Conventional `create` with the whole body.
  Future<String> create(
    Session session, {
    @FromBody() required String item,
  }) async => item;

  /// Conventional `update` with body fields.
  Future<String> update(
    Session session, {
    required UuidValue id,
    required String name,
    DateTime? due,
  }) async => name;

  /// Conventional `delete` returning nothing.
  Future<void> delete(Session session, {required UuidValue id}) async {}

  /// Custom action with an extra scope.
  @Post('/:id/archive')
  @RequireScopes([Scope('write')])
  Future<String> archive(Session session, {required UuidValue id}) async => '';

  /// Server-Sent Events at `/live-changes`.
  @Sse()
  Stream<String> liveChanges(Session session, {Size? size}) =>
      const Stream.empty();

  /// WebSocket at `/chat`, taking messages.
  Stream<String> chat(Session session, Stream<String> incoming) => incoming;

  /// WebSocket at `/ticks`, sending only.
  Stream<int> ticks(Session session) => const Stream.empty();
}
