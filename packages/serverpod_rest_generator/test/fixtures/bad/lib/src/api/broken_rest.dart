import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

/// Fixture: every generator error, one per method.
class BrokenRest extends RestEndpoint {
  /// Neither conventional nor annotated.
  Future<void> search(Session session, {String? q}) async {}

  /// Query param of an unsupported type.
  Future<List<String>> list(Session session, {List<String>? tags}) async => [];

  /// Route param with no matching Dart param.
  @Get('/:slug')
  Future<String> bySlug(Session session, {required UuidValue id}) async => '';

  /// Nullable path param.
  @Post('/:id/move')
  Future<void> move(Session session, {required UuidValue? id}) async {}

  /// `@FromBody` next to a body field.
  Future<void> create(
    Session session, {
    @FromBody() required String a,
    required String b,
  }) async {}

  /// Positional param that is not an incoming stream.
  Stream<String> watch(Session session, int x) => const Stream.empty();

  /// Stream method with a non-GET verb.
  @Post('/feed')
  Stream<String> feed(Session session) => const Stream.empty();

  /// @Sse on a method that is not a Stream.
  @Get('/not-a-stream')
  @Sse()
  Future<String> notAStream(Session session) async => '';

  /// @Sse on a method that takes incoming messages.
  @Sse()
  Stream<String> talk(Session session, Stream<String> incoming) => incoming;

  /// Neither a Future nor a Stream.
  String replace(Session session, {required UuidValue id}) => '';

  /// Two route annotations.
  @Get('/a')
  @Post('/b')
  Future<void> twice(Session session) async {}

  /// `@FromBody` on a GET.
  @Get('/c')
  Future<void> bodyOnGet(
    Session session, {
    @FromBody() required String c,
  }) async {}
}
