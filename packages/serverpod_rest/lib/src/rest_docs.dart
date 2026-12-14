import 'package:serverpod/serverpod.dart';

import 'rest_routes.dart';

/// Path of the served OpenAPI description, relative to the `/api` mount.
const restOpenApiPath = '/openapi.json';

/// Path of the served API reference page, relative to the `/api` mount.
const restDocsPath = '/docs';

/// The routes that serve [openApiJson] at `/api/openapi.json` and an API
/// reference page for it at `/api/docs`.
///
/// The page is rendered by Scalar (pinned to a tested version), loaded from
/// the jsDelivr CDN, so viewing it needs internet access. Both routes are public: only serve them where
/// the API description may be seen by anyone.
List<RestRouteEntry> restDocsRoutes(String openApiJson) => [
  RestRouteEntry(
    Method.get,
    restOpenApiPath,
    (session, request) => Response.ok(
      body: Body.fromString(openApiJson, mimeType: MimeType.json),
    ),
  ),
  RestRouteEntry(
    Method.get,
    restDocsPath,
    (session, request) =>
        Response.ok(body: Body.fromString(_docsPage, mimeType: MimeType.html)),
  ),
];

/// The API reference page; `openapi.json` resolves next to `/api/docs`.
const _docsPage = '''
<!doctype html>
<html>
  <head>
    <title>API reference</title>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
  </head>
  <body>
    <div id="app"></div>
    <script src="https://cdn.jsdelivr.net/npm/@scalar/api-reference@1.88.0"></script>
    <script>Scalar.createApiReference('#app', { url: 'openapi.json' });</script>
  </body>
</html>
''';
