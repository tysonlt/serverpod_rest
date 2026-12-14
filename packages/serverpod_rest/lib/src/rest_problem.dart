import 'dart:convert';

import 'package:serverpod/serverpod.dart';

/// The media type of an RFC 9457 problem details body.
const problemJsonMimeType = MimeType('application', 'problem+json');

/// Titles for the statuses REST errors commonly use. A problem with
/// `type: about:blank` takes the status's reason phrase as its title.
const _titles = {
  400: 'Bad Request',
  401: 'Unauthorized',
  403: 'Forbidden',
  404: 'Not Found',
  405: 'Method Not Allowed',
  409: 'Conflict',
  410: 'Gone',
  412: 'Precondition Failed',
  415: 'Unsupported Media Type',
  422: 'Unprocessable Content',
  429: 'Too Many Requests',
  500: 'Internal Server Error',
  501: 'Not Implemented',
  503: 'Service Unavailable',
};

/// An error response with an RFC 9457 `application/problem+json` body:
///
/// ```json
/// {"type": "about:blank", "title": "Bad Request", "status": 400,
///  "detail": "Invalid value for \"id\".", "param": "id"}
/// ```
///
/// [detail] is the human-readable explanation; [param] (an extension member)
/// names the Dart parameter that was missing or invalid; [extensions] adds
/// further members.
Response restProblem(
  int status, {
  String? detail,
  String? param,
  Map<String, Object?> extensions = const {},
}) {
  final problem = {
    'type': 'about:blank',
    if (_titles[status] case final title?) 'title': title,
    'status': status,
    'detail': ?detail,
    'param': ?param,
    ...extensions,
  };
  return Response(
    status,
    body: Body.fromString(jsonEncode(problem), mimeType: problemJsonMimeType),
  );
}
