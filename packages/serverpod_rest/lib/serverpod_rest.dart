/// REST resources for Serverpod.
///
/// Declare classes extending [RestEndpoint] in `lib/src/api/**/*_rest.dart`,
/// then run `dart run serverpod_rest_generator` to produce the routes.
library;

export 'src/annotations.dart';
export 'src/rest_docs.dart';
export 'src/rest_endpoint.dart';
export 'src/rest_exception.dart';
export 'src/rest_problem.dart';
export 'src/rest_request.dart';
export 'src/rest_response.dart';
export 'src/rest_schema.dart';
export 'src/rest_routes.dart';
export 'src/run_rest.dart';
export 'src/run_sse.dart';
export 'src/run_web_socket.dart';
