# serverpod_rest

An experiment in adding **REST resources** to [Serverpod](https://serverpod.dev)
4.2: plain JSON over HTTP, Server-Sent Events and WebSockets, declared as Dart
classes, served by the same Serverpod process with its sessions, auth and
serialization, and **kept out of the generated Dart client**.

> **Status: experiment.** Not published to pub.dev, and the API may change
> with feedback from the Serverpod maintainers.

The aim is to find out whether this is generic enough to propose upstream.
Design notes, decisions and status live in [`docs/plan.md`](docs/plan.md).
Licensed under [BSD-3-Clause](LICENSE).

## Contents

- [Packages](#packages)
- [Quick start (example)](#quick-start-example)
- [Declaring a resource](#declaring-a-resource)
  - [Routes](#routes)
  - [Parameters](#parameters)
  - [Auth](#auth)
  - [Errors](#errors)
  - [Responses](#responses)
- [Streams](#streams)
  - [WebSockets](#websockets)
  - [Server-Sent Events](#server-sent-events)
- [Generator](#generator)
- [OpenAPI](#openapi)
- [Tests](#tests)
  - [Fuzzing the API](#fuzzing-the-api)
- [Findings for an upstream discussion](#findings-for-an-upstream-discussion)

## Packages

| Path | What it is |
|---|---|
| `packages/serverpod_rest` | Runtime: `RestEndpoint`, annotations, `RestResponse`, `runRest`, `runSse`, `runWebSocket`, `RestRoutes`, `restDocsRoutes`. |
| `packages/serverpod_rest_generator` | CLI that reads `lib/src/api/**/*_rest.dart` and writes `lib/src/generated_rest/api_routes.dart` plus `openapi.json`. |
| `example/example_server` | Serverpod 4.2 example with projects, tasks, live task events and chat. |
| `example/example_client` | Its generated client, which contains no REST classes. |
| `example/example_web` | Browser page using a TypeScript client generated from `openapi.json`, served at `/app/index.html`. |

The repo is a pub workspace: run `dart pub get` at the root.

## Quick start (example)

```bash
cd example/example_server
dart run serverpod_rest_generator          # after changing lib/src/api/**
serverpod start -- --apply-migrations      # embedded Postgres, no Docker
```

```bash
curl -H 'Authorization: Bearer writer' -X POST -d '{"name":"Demo"}' \
  localhost:8182/api/v1/projects
curl -H 'Authorization: Bearer reader' localhost:8182/api/v1/projects
```

The example accepts two fixed test tokens: `reader` (scope `read`) and
`writer` (`read` + `write`). In development it also serves the API reference
at <http://localhost:8182/api/docs> and a demo page at
<http://localhost:8182/app/index.html>.

## Declaring a resource

One class per `*_rest.dart` file under `lib/src/api/`, extending
`RestEndpoint`. It does not extend Serverpod's `Endpoint`, so
`serverpod generate` ignores it and it never reaches the client.

```dart
// lib/src/api/v1/projects_rest.dart  →  /api/v1/projects
class ProjectsRest extends RestEndpoint {
  @override
  bool get requireLogin => true;

  @override
  Set<Scope> get requiredScopes => {ExampleScopes.read};

  Future<List<Project>> list(Session session, {bool? archived}) => ...;   // GET    /
  Future<Project> get(Session session, {required UuidValue id}) => ...;   // GET    /:id

  @RequireScopes([ExampleScopes.write])
  Future<Project> create(Session session, {@FromBody() required Project project}) => ...; // POST / → 201

  @RequireScopes([ExampleScopes.write])
  Future<void> delete(Session session, {required UuidValue id}) => ...;   // DELETE /:id → 204

  @Post('/:id/archive')
  @RequireScopes([ExampleScopes.write])
  Future<Project> archive(Session session, {required UuidValue id}) => ...;
}
```

### Routes

- Folders become URL segments, `[name]` folders become path params, and
  snake_case becomes kebab-case:
  `api/v1/projects/[projectId]/tasks_rest.dart` → `/api/v1/projects/:projectId/tasks`.
- Conventional names: `list` (GET `/`), `get` (GET `/:id`), `create`
  (POST `/`, 201), `update` (PATCH `/:id`), `replace` (PUT `/:id`) and
  `delete` (DELETE `/:id`).
- Any other method needs `@Get`, `@Post`, `@Put`, `@Patch` or `@Delete` with a
  path relative to the resource, unless it returns a `Stream` (see below).
- A `Future<void>` method answers 204.

### Parameters

- **Path:** a named param whose name matches a `:name` or `[name]` segment.
- **Query** (GET and DELETE): `String`, `int`, `double`, `bool`, `UuidValue`,
  `DateTime` or an enum. Nullable means optional.
- **Body** (POST, PUT and PATCH): one `@FromBody()` param takes the whole JSON
  body; otherwise each remaining param is a key of a JSON object.
- **Request:** a named param of type `Request` (Relic's, exported by
  `package:serverpod/serverpod.dart`) receives the HTTP request, for headers
  such as `If-None-Match`. It works on SSE and WebSocket methods too, and is
  left out of the OpenAPI description.
- Everything is decoded with the project's `Protocol`, as in RPC. Bad input
  is a 400 that names the Dart parameter (see Errors).

### Auth

`requireLogin` and `requiredScopes` work as on `Endpoint`, using the normal
`Authorization: Bearer` header. `@RequireScopes([...])` adds scopes for one
method. The results are 401 (not signed in) and 403 (missing scope).

### Errors

Every error is an [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457) problem,
`application/problem+json`:

```json
{"type": "about:blank", "title": "Bad Request", "status": 400,
 "detail": "Invalid value for \"id\".", "param": "id"}
```

- A JSON body is checked against its schema in the OpenAPI description
  (below) before any argument is decoded. A mismatch is a 400 that lists
  every bad field as a JSON Pointer:
  `{…, "detail": "Request body does not match its schema.", "errors": [{"pointer": "#/title", "detail": "Required."}, {"pointer": "#/priority", "detail": "Must be one of: low, normal, high."}]}`.
  Unknown properties are allowed, as the schema does not forbid them.
- `RestException(status, message, param: …)` (or `RestException.badRequest` /
  `.notFound`) sends any status, with `message` as `detail`.
- A Serverpod exception (`exception:` in a `.spy.yaml`) is a 409 Conflict with its
  class as `exception` and its fields as `data`, e.g.
  `{"type": "about:blank", "title": "Conflict", "status": 409, "exception": "ProjectArchivedException", "data": {"projectId": "…"}}`.
  The request was valid; the method refused it.
- 401 and 403 have `detail` "Not authenticated." / "Insufficient access.".
- Anything else is a 500 with no detail, logged on the session.

`restProblem(status, detail:, param:, extensions:)` builds the same response
for custom code.

### Responses

JSON from Serverpod's protocol encoding, so `serverOnly` fields stay hidden.
Serverpod's `__className__` tags are removed; set
`bool get includeClassNames => true` on a resource to keep them.

Return `Future<RestResponse<T>>` instead of `Future<T>` to set the status or
headers. The status defaults to the method's usual one, and a `null` body
sends none:

```dart
Future<RestResponse<Project>> get(
  Session session, {
  required UuidValue id,
  required Request request,
}) async {
  final project = await _find(session, id);
  final etag = _etag(project);
  if (request.headers['if-none-match']?.contains(etag) ?? false) {
    return RestResponse.notModified(headers: {'etag': etag});
  }
  return RestResponse(project, headers: {'etag': etag});
}
```

The OpenAPI description shows `T` with the default status; other statuses
and headers set this way are not described.

## Streams

A method returning a `Stream` is served at `GET <resource>/<method-name>`,
kebab-cased, or at the path of an explicit `@Get(...)`. It is a
**WebSocket** unless it is annotated `@Sse()`.

### WebSockets

```dart
// GET /api/v1/chat/join?room=… — takes ChatMessages, sends ChatMessages.
Stream<ChatMessage> join(Session session, Stream<ChatMessage> incoming, {required String room}) => ...;

// GET /api/v1/prices/ticks — sends only.
Stream<Price> ticks(Session session) => ...;
```

A positional `Stream<In>` after the `Session` receives the client's messages.
Without one, the socket only sends, and a client message closes it with 4400.

Each item is sent as `event: <ClassName>` and `data: <json>`, with a `: ping`
comment every 20 s. Auth uses the bearer header. Browsers should read the
stream with `fetch()` (e.g. `@microsoft/fetch-event-source`), because
`EventSource` cannot send headers.

Browsers cannot set headers on a WebSocket, so the **first message
authenticates**: `{"token": "<auth key>"}`, or `{}` when no login is needed.
Serverpod's own streaming methods do the same. Every later message, in either
direction, is one JSON text frame. Failures close the socket:

| Code | Meaning |
|---|---|
| 1000 | The method's stream ended. |
| 4400 | Invalid message or param, or a 400 `RestException`. |
| 4401 | Bad or missing token, or no auth message within 10 s. |
| 4403 | Missing scope. |
| 4415 | Binary frame. |
| 4500 | Unexpected error (logged). |

From a browser console on `http://localhost:8182/`:

```js
const ws = new WebSocket('ws://localhost:8182/api/v1/chat/join?room=lobby');
ws.onopen = () => ws.send(JSON.stringify({ token: 'writer' }));
ws.onmessage = (e) => console.log(JSON.parse(e.data));
ws.onclose = (e) => console.log('closed', e.code, e.reason);
// then: ws.send(JSON.stringify({ text: 'hello' }))
```

### Server-Sent Events

`@Sse()` serves a send-only Stream method as Server-Sent Events instead. SSE
is plain HTTP, so it works through proxies that block WebSockets, and it
authenticates with the normal bearer header:

```dart
// GET /api/v1/live/events?projectId=…
@Sse()
Stream<TaskEvent> events(Session session, {UuidValue? projectId}) => ...;
```

## Generator

```bash
dart run serverpod_rest_generator [--directory <server dir>] [--output <file>] [--openapi <file>]
```

It uses `package:analyzer` like `serverpod_cli`, reads the models with
`serverpod_cli`'s own model analyzer, and writes one formatted
file with `registerApiRoutes(Serverpod pod, {bool serveDocs = false})`. Call
that in `server.dart` before `pod.start()`. Problems are reported as `file:line: Class.method: …`;
the generator then exits with 1 and writes nothing. Examples: a public method
with no route, an unsupported query type, a `:param` with no matching
parameter, a nullable path param, two `@FromBody` params, or a method that
returns neither a `Future` nor a `Stream`.

## OpenAPI

The generator also writes an OpenAPI 3.1 description,
`lib/src/generated_rest/openapi.json`:

- One operation per route, with path params under their Dart names
  (`/api/v1/projects/{projectId}/tasks/{id}`). The `operationId` combines the
  resource path and the method name (`v1ProjectsTasksCreate`). Summaries and
  descriptions come from the methods' `///` comments.
- Schemas for models and enums combine the generated Dart classes (field
  types, docs) with the model definitions from `serverpod_cli`'s model
  analyzer, the one `serverpod generate` uses. That covers module models,
  inherited (`extends:`) fields and `jsonKey=` names. Fields that are not
  `scope=all` are left out. A field is required when it is not nullable and
  has no default. A nullable field also allows `null`.
- Date-times and UUIDs carry a `pattern` as well as a `format`, because JSON
  Schema treats `format` as a hint. The date-time pattern takes only what Dart
  parses (upper-case `T`, real month, day, time and offset ranges).
- Operations with a path param document a 404.
- Every error response is described as an RFC 9457 problem.
- `bearerAuth` security on operations that need a login or scopes. The scope
  names are listed as roles. They are read from `requireLogin` /
  `requiredScopes` getters that return a literal (`=> true`,
  `=> {Scopes.read}`) and from `@RequireScopes`. A getter that cannot be read
  statically counts as "login required".
- SSE is described as a `text/event-stream` response with the item schema in
  `x-sse-item`. WebSockets cannot be expressed in OpenAPI, so they are a 101
  response with `x-websocket` (auth, incoming and outgoing schemas).
- Types it cannot describe (e.g. `ByteData`) are allowed any value, and the
  generator prints a warning.

The description is also embedded in `api_routes.dart`. Routes check request
bodies against it, and `registerApiRoutes(pod, serveDocs: true)` serves it at `/api/openapi.json`,
plus an API reference page at `/api/docs`. Both are public, so the example
turns them on only in development. The page loads
[Scalar](https://github.com/scalar/scalar) from the jsDelivr CDN. A resource
whose route would be `/docs` or `/openapi.json` is a generator error.

Any OpenAPI tool can use it. `example/example_web` is a small page that calls
the API through `openapi-typescript` types and `openapi-fetch`:

```bash
cd example/example_web
npm install
npm run build   # types from openapi.json, tsc --strict, bundle to example_server/web/app/
```

The bundle `app.js` is committed so the server serves the page without Node.
It runs on the same origin as the API, so no CORS is needed. The server
serves it at `/app` with `no-cache`, so a rebuilt bundle shows up on reload.

Generated OpenAPI clients do not cover streams, so the page also has
`src/rest_streams.ts`, a small typed helper you can copy:

```ts
// SSE over fetch (EventSource cannot send an Authorization header).
for await (const { data } of readEvents<TaskEvent>('/api/v1/live/events', {
  query: { projectId }, token, signal,
})) { /* data.task … */ }

// WebSocket with first-message auth; close codes in RestCloseCode.
const chat = RestSocket.open<ChatMessage, ChatMessage>('/api/v1/chat/join', {
  query: { room: 'lobby' }, token, onMessage: (m) => { /* … */ },
});
chat.send({ text: 'Hi' });
```

The path and query params are checked against the generated `paths`. The
item types are passed in, because OpenAPI 3.1 has nowhere standard to put
them. A refused SSE stream throws `RestStreamError` with the problem body.

## Tests

```bash
cd packages/serverpod_rest && dart test             # request body schema checks
cd packages/serverpod_rest_generator && dart test   # routes, binding, OpenAPI, every error, example up to date
cd example/example_server && dart test test/live    # end to end; needs `serverpod start`
cd example/example_web && npm run build             # TypeScript client type-checks against the spec
```

### Fuzzing the API

[Schemathesis](https://schemathesis.readthedocs.io) reads the served
description and sends generated requests, valid and invalid, checking each
response against the spec. With the example server running:

```bash
cd example/example_server
uvx schemathesis run http://localhost:8182/api/openapi.json
```

`schemathesis.toml` there sets a dev token with every scope, skips the
stream routes, and only probes standard HTTP methods. It writes junk
projects and tasks into the dev database.

It found, and the generator or example now handles: undocumented 404s,
`null` accepted for non-nullable fields, a 500 on a non-UTF-8 body,
date-times that Dart rolls over (`2026-06-31`), a task list that answered
200 for a deleted project, and a Serverpod exception on a valid request
being a 400 (now 409). This remains:

- **Database limits are 500s.** A string containing `\u0000` (Postgres logs
  `insufficient data left in message`; its text type cannot hold NUL) and a
  year-0000 date-time are valid JSON and valid RFC 3339, so the schema allows
  them, but Postgres refuses to store them. Any code that writes such values
  hits the same.

## Findings for an upstream discussion

- **Keeping REST out of the client works** without touching Serverpod: a base
  class that is not `Endpoint`, plus a separate generator.
- **Authenticated sessions for streams** need
  `SessionInternalMethods.createWebCallSession` (an implementation import),
  because the web request's session closes when the handler returns. A public
  API would remove the only internal import.
- **Web sessions do not carry the request.** `WebCallSession` passes no
  `Request` to `Session` (only `MethodStreamSession` does), so
  `session.request` is null in web routes. Methods get headers through a
  `Request` param instead; setting it on web sessions would make that
  unnecessary.
- **SSE needed Serverpod 4.2.** On 4.1 (`relic_io` 2.0.1) streamed bodies were
  held in dart:io's 8 KB output buffer
  ([relic#315](https://github.com/serverpod/relic/issues/315),
  [relic#455](https://github.com/serverpod/relic/issues/455); fixed in
  `relic_io` 2.1.0-rc.1 by [relic#460](https://github.com/serverpod/relic/pull/460)).
  Serverpod 4.2 serves the web server with `relic_native`, which does not
  buffer.
- **Relic routing rules** shaped the generated code. Separate `addRoute`
  calls that share a prefix conflict, so every route goes into one mounted
  `Route`. Params at the same position must share a name, so the generator
  names them by segment index (`p2`) and maps them back to Dart names.
- **WebSocket close codes** must be 1000 or 3000–4999 (`web_socket`'s
  `checkCloseCode`). Codes like 1003 or 1007 throw.
- **Token-in-subprotocol auth** (`Sec-WebSocket-Protocol`) is not possible
  yet: Relic cannot select a subprotocol, so Chrome fails the handshake.
- **Tooling:** `serverpod start`'s hot reload did not apply generated routes
  together with runtime changes (a restart was needed), and its code
  generation does not run this generator. Folding the analysis into
  `serverpod generate` is the natural next step, as is mounting on the API
  server.
- **Serverpod's model analyzer is usable, but only through internals.** The
  generator depends on `serverpod_cli` and calls `GeneratorConfig.load`,
  `ModelHelper.loadProjectYamlModelsFromDisk` and
  `SerializableModelAnalyzer`. `ModelHelper`/`ModelSource` are not exported,
  and `GeneratorConfig.load` reads a CLI global
  (`CommandLineExperimentalFeatures.instance`) that must be initialised
  first. A public "load this project's models" call would remove all three
  implementation imports. It also needs a client package to exist, so the
  test fixtures carry a stub one.
- **Relic answers 400 to an unknown method** such as `QUERY`. RFC 9110 suggests
  501; known but unrouted methods already get 405 with `Allow`.
