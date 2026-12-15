# serverpod_rest — experiment plan

**Date:** 2026-12-14 · **Serverpod:** 4.2.0 (was 4.1.1 until session 2) · **Dart:** 3.13

## Goal

Prove that REST resources can be declared as Dart classes under `lib/src/api/`,
served by the same Serverpod process with Serverpod's sessions, auth and
serialization, and kept **out** of the generated Dart client. Generic enough to
propose upstream to Serverpod.

## Non-goals (v1)

- Generated Dart or TypeScript REST clients.
- Model params flattened into query strings (GET/DELETE accept simple types only).
- Mounting on the API server (needs a Serverpod core hook; see "Upstream").

## Design

### Folder routing

```
lib/src/api/v1/projects_rest.dart                        → /api/v1/projects
lib/src/api/v1/projects/[projectId]/tasks_rest.dart      → /api/v1/projects/:projectId/tasks
lib/src/api/v1/live_rest.dart                            → /api/v1/live/events (Stream method `events`)
```

- One class per `*_rest.dart` file, extending `RestEndpoint` (NOT `Endpoint`,
  so `serverpod generate` ignores it and it never reaches the client).
- Folder names become URL segments; `[name]` folders become path params.
- snake_case file/folder names become kebab-case URL segments.
- The `api` folder name is the URL root.

### Method → route conventions

| Method | Route | Success |
|---|---|---|
| `list` | `GET /` | 200 |
| `get` | `GET /:id` | 200 |
| `create` | `POST /` | 201 |
| `update` | `PATCH /:id` | 200 |
| `replace` | `PUT /:id` | 200 |
| `delete` | `DELETE /:id` | 204 (`void`), else 200 |
| other | `@Get/@Post/@Put/@Patch/@Delete('/sub/:id')` required | 200, or 204 for `void` |
| returns `Stream<T>` | `GET /<method-name>` (kebab-case), served as a WebSocket | socket |
| `@Sse()` + returns `Stream<T>` | `GET /<method-name>`, served as Server-Sent Events | stream |

Stream methods are WebSockets by default; `@Sse()` opts into Server-Sent
Events (decided 2026-12-14: the user found choosing SSE vs WebSocket from the
method signature too magic). A positional `Stream<In> incoming` after
`Session` only decides whether a WebSocket takes client messages; without
it the socket is send-only (`runWebSocket<Never>(receivesMessages: false)`,
and a client message closes it with 4400). `@Sse()` on a non-Stream method
or on one with an incoming stream is an error.

Stream methods need no route annotation (one path per method, so they cannot
clash); `@Get(path)` overrides the path, and any other verb on a Stream method
is an error. Other public methods with neither a conventional name nor an
annotation are a generator error. Path params use Relic's `:name` syntax in annotations.

Per-method scopes: `@RequireScopes([ExampleScopes.write])` adds to the
resource's `requiredScopes` (a `List`, because const sets cannot hold `Scope`,
which overrides `==`). The generator reads it with `computeConstantValue()` and
emits `methodScopes: {Scope('write')}`.

### Parameter binding

- Path: `:name` / `[name]` → named param `name`.
- Query (GET/DELETE): `String`, `int`, `double`, `bool`, `UuidValue`,
  `DateTime`, enums.
- Body (POST/PUT/PATCH): one `@FromBody()` param takes the whole JSON body;
  otherwise remaining params are keys of a JSON object.
- All typed decoding goes through the project's `Protocol().deserialize<T>()`.
- Unsupported types / unmatched path params are generator errors.

### Runtime (package `serverpod_rest`)

- `RestEndpoint` base: `requireLogin`, `requiredScopes` getters (same semantics
  as `Endpoint`), plus `includeClassNames` (default `false`).
- `encodeRestJson` (`rest_json.dart`, not exported): protocol encoding
  (`toEncodableForProtocol`, so `serverOnly` fields stay hidden), then every
  `__className__` key removed at any depth unless the resource sets
  `includeClassNames`. Serverpod has no encode without the tag: generated
  `toJson()` and `toJsonForProtocol()` both write it. Used by `runRest` and
  `runSse`.
- Annotations: `Get`, `Post`, `Put`, `Patch`, `Delete`, `FromBody`,
  `RequireScopes` (`FromBody`, not `Body`: Relic exports a `Body` class).
- `RestException(statusCode, message)`.
- `runRest(...)` helper used by generated routes:
  - auth via `EndpointDispatch.canUserAccessEndpoint` → 401 / 403
  - result encoded with `encodeRestJson`
  - every error is an RFC 9457 problem (`application/problem+json`,
    `restProblem` in `rest_problem.dart`): `type: about:blank`, `title`
    (status phrase), `status`, `detail`, plus extension `param` (Dart param
    name) for parameter errors
  - `RestException(status, message, param:)` → its status, `detail`, `param`
  - `SerializableException` → 409 Conflict (was 400 until session 4) with
    `exception` (class name) and `data`
    (fields, no `__className__`)
  - 401/403 → `detail` "Not authenticated." / "Insufficient access."
  - anything else → 500, no detail, `session.log`
- `runSse(...)`: `text/event-stream` via `Body.fromDataStream`, `event:` named
  after the item's class, `data:` JSON, heartbeat comment every 20 s. The stream
  runs on its own session (the web request session is closed when the handler
  returns), closed on client disconnect (`onCancel`). That session is created
  with `SessionInternalMethods.createWebCallSession(authenticationKey: …)` via
  the package's ONE implementation import, so the stream keeps the caller's
  auth (`pod.createSession()` would lose it). Upstream: make this public.
- `runWebSocket<In>(...)`: returns Relic's `WebSocketUpgrade`. Auth is the
  client's **first message**, `{"token": "<auth key>"}` (`{}` when no login is
  needed), as Serverpod's own streaming methods do; then a session is created
  with that key (same internal `createWebCallSession` as SSE), access is
  checked, and the method gets `Stream<In>` of later messages (each JSON text
  frame decoded with the protocol). Output items go out as JSON text frames
  (`encodeRestJson`). No ack message after auth. `allowAnyOrigin: true`, safe
  because auth never uses cookies. Close codes (`RestCloseCode`): 1000 stream
  ended; 4400 bad message/param/400; 4401 no/bad token or 10 s auth timeout;
  4403 scopes; 4415 binary frame; 4500 internal error (logged). Only 1000 and
  3000–4999 are allowed (`web_socket`'s `checkCloseCode` throws otherwise).
  Path/query errors also close with 4400 (args are decoded inside `open`).
- `RestRoutes` / `RestRouteEntry`: all routes go into ONE `Route` mounted once
  with `pod.webServer.addRoute(routes, '/api')`; its `injectIn` calls
  `router.add(method, path, handler)` per entry. (Separate `addRoute` calls
  that share a prefix throw "Conflicting children" in Relic.)

### Generator (package `serverpod_rest_generator`)

- CLI: `dart run serverpod_rest_generator` from the server package.
- Uses `package:analyzer` (like `serverpod_cli`), not build_runner — one output
  file aggregated from many inputs.
- Output: `lib/src/generated_rest/api_routes.dart` (NOT under
  `lib/src/generated/`, which `serverpod generate` owns) with
  `registerApiRoutes(Serverpod pod)`, formatted by running `dart format` on
  it (no `dart_style` dependency: no release fits analyzer 12.1). Options:
  `--directory <server dir>`, `--output <file>`.
- Code: `lib/src/route_path.dart` (folders → segments → Relic route),
  `resource_analyzer.dart` (analyzer → model + errors), `code_writer.dart`
  (model → source), `generator.dart` (`generateRestRoutes`), `bin/` CLI.
- Resources are ordered by route; methods by declaration. Each resource is
  imported as `_r<n>` and held in a variable named after its literal URL
  segments (`v1ProjectsTasks`), so equal class names in `v1`/`v2` can't clash.
- Parameter types are written unprefixed and imported via the resource
  file's own unprefixed import that provides them (rewritten relative to the
  output); types declared in the resource file use its `_r<n>` prefix.
  Anything else is an error.
- Errors (`file:line: Class.method: …`, exit 1, nothing written): unrouted
  public method, more than one route annotation, non-Future/Stream return,
  non-GET annotation on a Stream method, first param not a positional `Session`,
  positional params after `Session` other than a WebSocket's `Stream<In>`,
  `@Sse` on a non-Stream method or one with an incoming stream, unsupported query/path type, nullable path param,
  unmatched `:param`, more than one `@FromBody`, `@FromBody` plus body fields,
  `@FromBody` on GET/DELETE, compile errors in the resource file.
- Success status: 204 for `Future<void>`, 201 for `create`, else 200.
- **Relic path-param rule:** params at the same trie position must share a
  name (`/projects/:id` and `/projects/:projectId/tasks` throw). So the
  generator names Relic params by segment index below the mount (`/v1/projects/:p2`,
  `/v1/projects/:p2/tasks/:p4`) and maps each back to the Dart param name.

### Auth for streams (decided 2026-12-14)

Browsers cannot set headers on `WebSocket` or `EventSource`.
- WebSockets: token in the first message (above). Cookie auth can be added
  later for cookie-mode projects (needs the Origin check back on).
- SSE: keep `Authorization: Bearer`; browsers use `fetch()` streaming
  (e.g. `@microsoft/fetch-event-source`), not `EventSource`.
- Rejected: query-string tokens (end up in proxy logs); `Sec-WebSocket-Protocol`
  tokens (Relic cannot select a subprotocol, so Chrome fails the handshake;
  see "Upstream").

### Hosting

Web server (same process, port configurable). Its middleware already builds an
authenticated `Session` from `Authorization: Bearer`.

## Example project

`example/example_server` from `serverpod create --template server --no-redis --no-auth --ide none`.

- Ports moved off Safe Signal's defaults: API 8180, insights 8181, web 8182,
  Postgres 8190.
- Models: `Project`, `Task` (`.spy.yaml`, DB-backed), `TaskEvent` (SSE payload).
- Custom `authenticationHandler`: fixed test tokens → scopes
  (`reader` → `{read}`, `writer` → `{read, write}`). No auth module.
- Resources:
  - `api/v1/projects_rest.dart` — full CRUD + `@Post('/:id/archive')`.
  - `api/v1/projects/[projectId]/tasks_rest.dart` — nested list/create/get.
  - `api/v1/live_rest.dart` — SSE stream of `TaskEvent` from `session.messages`.
  - `api/v1/chat_rest.dart` — WebSocket chat rooms at
    `/api/v1/chat/join?room=…` (`ChatMessage` model; sender set from the user).

## Build order

1. **Scaffold** repo, packages, example project; set ports.
2. **Runtime package** (`RestEndpoint`, annotations, `runRest`, `runSse`).
3. **Hand-written spike**: in the example, hand-write the routes the generator
   will later emit for `projects` + `live`. Verify with curl.
4. **Generator** that emits exactly the spike's shape; delete the hand-written
   routes; regenerate; re-verify.
5. **Nested resource** (`[projectId]`) + error cases.
6. **Client-exclusion check**: `grep -r "ProjectsRest\|TasksRest\|LiveRest" example/example_client` → no hits.

## Commands the build will run

- `serverpod create …` (scaffold), `dart pub get`
- `serverpod generate` (models)
- `dart run serverpod_rest_generator`
- `serverpod start -- --apply-migrations` (example server, embedded Postgres)
- `curl` checks against `localhost:8182`
- `dart analyze`

## Verification checklist

Verified against the hand-written spike, then again against the generated
routes (curl, 2026-12-14):

- [x] CRUD on `/api/v1/projects` with correct status codes (200/201/204).
- [x] Custom action `POST /api/v1/projects/:id/archive`.
- [x] Nested `GET/POST /api/v1/projects/:projectId/tasks`.
- [x] Query binding (`?archived=`, enum `?priority=high`), path binding,
      `@FromBody` binding, body-field binding (String, enum, DateTime).
- [x] No token → 401; `reader` token on write → 403.
- [x] Missing record → 404 via `RestException`; bad JSON / bad uuid / bad enum /
      missing required field → 400.
- [x] SSE `GET /api/v1/live/events` (on Serverpod 4.2.0): `: connected`, then
      each `TaskEvent` within ~50 ms of the POST; `?projectId=` filters out
      other projects; `: ping` at 20 s; 401 without token. (Failed on 4.1.1:
      see open issue 1.)
- [x] WebSocket `/api/v1/chat/join?room=…` (Dart test client, 2026-12-14):
      two clients in one room both receive a message with server-set sender;
      (with `@RequireScopes([write])`, since removed) reader → 4403; bad/missing token → 4401; non-JSON first message → 4401;
      no first message → 4401 after 10 s; invalid message → 4400; binary →
      4415; plain HTTP GET → 400 "Not a WebSocket upgrade request".
- [x] Example client contains no REST classes (`grep` → no hits; RPC
      `greeting` endpoint still present).

Re-verified against the generated routes in session 2 (SSE excepted).

## Status (2026-12-15, session 4)

Done (uncommitted):
- **Model schemas from Serverpod's analyzer.** `model_index.dart` now loads
  models through `serverpod_cli` (`GeneratorConfig.load` →
  `ModelHelper.loadProjectYamlModelsFromDisk` →
  `SerializableModelAnalyzer.extractModelDefinition` +
  `resolveModelDependencies`). Our own `.spy.yaml` parser is gone. Schemas
  now include inherited fields, use `jsonKey=` names, skip `scope=none`, and
  cover module models. Needs two implementation imports and a CLI global
  (see feature request 5). Test fixtures got a stub `pubspec.yaml`,
  `config/generator.yaml` and client pubspec, which `GeneratorConfig.load`
  requires. Example models gained `LiveEvent` (parent of `TaskEvent`,
  `occurredAt`) and `ChatMessage.sentAt` (`jsonKey=sent_at`).
- **Nullability in schemas.** Nullable properties, list items, map values
  and body fields are `type: [X, "null"]` or `anyOf: [schema, {type: null}]`.
  Parameters and results still express it by being optional.
- **Request body validation.** `RestSpec` / `RestSchema`
  (`serverpod_rest/lib/src/rest_schema.dart`) check a JSON body against the
  embedded spec's schema before decoding. Generated routes pass
  `bodySchema: spec.requestBody('<operationId>')`. Errors are a 400 with
  RFC 9457 `errors: [{pointer, detail}]`, described in the spec's `Problem`
  schema. A non-UTF-8 body is now a 400, not a 500. Unit tests in
  `packages/serverpod_rest/test/`.
- **Date-time and UUID patterns.** JSON Schema `format` is only a hint, so
  both carry a `pattern`. Date-times are range-checked to what Dart parses
  without rolling over, plus a calendar check in the runtime checker. Only
  request bodies are checked: a `DateTime` query or path param still goes
  straight to Dart's parser (open issue 6).
- **404 documented** on every operation with a path param.
- **Send-only WebSocket in the example** (`LiveRest.feed`), with a live test
  for the 4400 close on any message.
- **Schemathesis** (`example_server/schemathesis.toml`, see the README's
  "Fuzzing the API"). Fixed what it found in our code, including a
  Serverpod exception on a valid request being a 400: it is now 409
  (decided by the user; documented on every non-stream operation). Not
  fixed:
  - database limits are 500s: `\u0000` in a string (Postgres logged
    `insufficient data left in message`) and year 0000;
  - Relic answers 400 to unknown methods like `QUERY` (ST204). Excluded via
    `unexpected-methods` in the toml; feature request 9.

Checks: `dart analyze` clean; generator tests 28, runtime tests 4, live
tests 15 pass; `npm run build` passes; Redocly lint is valid (5 warnings).

## Status (2026-12-14, session 3)

Done this session (items 1, 4 and 6 of the "what's left" list):
- Request access and custom responses. A named `Request` param is bound to
  the Relic request (`ParamSource.request`, classified before type lookup,
  left out of OpenAPI). `RestResponse<T>(body, status:, headers:)` and
  `.notModified()` are unwrapped by the analyzer (schema from `T`,
  `customResponse` flag so a `RestResponse<void>` is not discarded) and by
  `runRest` (default status, no body when `null`). Web sessions do not carry
  the request (`WebCallSession` passes none to `Session`; only
  `MethodStreamSession` does), so the param is the only way in. This is
  recorded in the README findings. Example: `projects.create` sends `Location`;
  `projects.get` sends a weak `ETag` and answers `If-None-Match` with a 304.
- Served docs. The generator embeds the compact spec in `api_routes.dart`.
  `registerApiRoutes(pod, serveDocs: true)` adds `restDocsRoutes`
  (`/api/openapi.json`, `/api/docs` with Scalar 1.88.0 pinned, from the CDN) to the same
  `RestRoutes` list. `/docs` and `/openapi.json` are reserved: the analyzer
  reports a resource that uses them as a normal `file:line` error. The example serves them only in the
  development run mode.
- `example/example_web`: a TypeScript page (`openapi-typescript` types,
  `openapi-fetch` calls, esbuild bundle). The bundle is committed to
  `example_server/web/app/` (served at `/app` with `no-cache`; the `/web` static route is `immutable` for a year, so a rebuilt bundle was never reloaded) so the server serves it without Node.
  `node_modules` and the generated `api.d.ts` are git-ignored. TypeScript is
  pinned to 5, because TypeScript 7 has no JS compiler API, which
  `openapi-typescript` 7.13 needs. Checked in Chrome: list, create (201 +
  Location), open (ETag), check for changes (304), add task, 403 problem
  with the reader token. The Scalar page renders the spec.
- Tests: generator 25 pass (Request/RestResponse binding and unwrapping, the
  reserved-path error, the embedded spec covered by the up-to-date check);
  live 14 pass (Location, 304, served spec equals the file, docs page).

## Status (2026-12-14, session 2)

Done this session:
- Run with `serverpod start` (embedded Postgres; Docker no longer needed).
- Generator built; `api_routes.dart` is now generated (the spike is gone).
  Its output matched the spike except variable names and the `name:` labels.
- WebSockets built (runtime `runWebSocket`, generator detection by the
  positional `Stream<In>` param, example `ChatRest`) and verified.
- Upgraded to Serverpod 4.2.0 (pins, `serverpod generate`, CLI via
  `dart pub global activate serverpod_cli 4.2.0`; `serverpod upgrade` refuses
  a pub-global install). SSE now works; full REST + WebSocket checks re-run
  on 4.2.0: all pass. 4.2.0 adds two `serverpod_future_call` columns, so a
  migration was needed (`migrations/20261214083947773`, made with
  `serverpod create-migration`); without it future-call polling errors at
  startup.
- Tests: `packages/serverpod_rest_generator/test/` (route mapping, fixture
  server `test/fixtures/good` for every route kind, `test/fixtures/bad` for
  every generator error, and a check that the example's checked-in
  `api_routes.dart` is up to date): 18 pass. `example_server/test/live/`
  end-to-end over HTTP against a running stack (REST, SSE, WebSocket incl.
  the 10 s auth timeout): 12 pass.
- relic#466 checked: SSE and WebSocket disconnects log as normal requests on
  the runner console, no handler errors.
- README written (usage + upstream findings).
- OpenAPI 3.1 output (decided: "simplest version"): the generator also writes
  `openapi.json` (`--openapi` to move it). Schemas come from the analyzer's
  Dart types (`json_schema.dart`) plus a `.spy.yaml` index
  (`model_index.dart`) for `serverOnly`, defaults and `serialized: byIndex`.
  Security is read statically from literal `requireLogin`/`requiredScopes`
  getters (`_AccessGetters`); unreadable counts as login required. SSE is
  described via `x-sse-item`, WebSockets via a 101 plus `x-websocket`.
  Unsupported types become `{}` with a warning. Generator tests: 23 pass
  (incl. the example's spec up to date).
- Errors are RFC 9457 problems (decided after the README). Example gained
  `ProjectArchivedException` (PATCH on an archived project) to cover the
  `SerializableException` path; live tests check every problem body.
- Open issue 2 decided and done: `includeClassNames`, default `false`.
- Open issue 3 fixed: `rest.path<T>('p2', name: 'id')`; errors say `"id"`.
- Full curl checklist re-run against the generated routes after a stack
  restart: all pass (SSE not re-tested). Generator error cases checked with a
  throwaway broken resource.
- Observed (cause not established): after regenerating `api_routes.dart` and
  changing `packages/serverpod_rest` while `serverpod start` was running,
  errors still said `"p2"` until `serverpod runner stop` + start. Either hot
  reload skips workspace packages, or the reload was rejected because the
  new routes needed the new runtime. Check the runner output next time.

## Status (2026-12-14, end of session 1)

Done:
- Repo scaffolded (root pub workspace: 2 packages + example server/client).
  `git init` done, nothing committed.
- Runtime package `packages/serverpod_rest` complete except the SSE fix.
- Example models, auth, three resources, migrations.
- Hand-written spike `example/example_server/lib/src/generated_rest/api_routes.dart`
  (replaced by generated output in session 2) wired in `lib/server.dart`; all non-SSE checks pass.

Not started (then): the generator — done in session 2.

## Open issues

1. ~~SSE delivers nothing.~~ Fixed by upgrading to Serverpod 4.2.0, no code
   change. Cause (confirmed with a Relic-only probe server): `relic_io` 2.0.1
   streams a body with `httpResponse.addStream(...)` and leaves dart:io's
   `bufferOutput` on, so writes under 8 KB wait until 8 KB or the end.
   Known upstream: relic#315 (closed with "use `Hijack`"), relic#455, fixed
   by relic#460 in `relic_io` 2.1.0-rc.1 (not stable yet). Serverpod 4.2.0
   serves the web server with `relic_native` instead of `relic_io`, which
   does not buffer. A Serverpod app still on the `dart:io` adapter needs
   `relic_io` >= 2.1.0. Watch relic#466 (`relic_native` logs a client
   disconnect as a handler error).
2. ~~`__className__` in responses.~~ Decided: stripped by default;
   `RestEndpoint.includeClassNames => true` keeps it per resource. Verified
   with curl both ways (single object and list).
3. ~~Internal param names in errors.~~ Fixed: `RestRequest.path` takes
   `name:`; the generator passes the Dart name.
4. `RestRoutes.handleCall` is unreachable (throws `StateError`); fine for the
   prototype, but upstream wants a public way to inject a handler object.
5. ~~Status of a Serverpod exception.~~ Decided (user, 2026-12-15): 409
   Conflict, since the request was valid and the method refused it.
6. **Query and path params are not schema-checked.** Only JSON bodies go
   through `RestSchema`. A `DateTime` query param of `2026-06-31` still rolls
   over to July 1 in Dart's parser. No example route has one yet.

## Next steps

OpenAPI (simplest version) is built; see "Status". Redocly lint
(recommended rules, 2026-12-14): no structural errors; the one error
(`no-empty-servers`) is fixed with a relative `servers: [{url: /}]`. Remaining
warnings are accepted: no `license` (the app's choice), the WebSocket
operations (chat, feed) have only a 101, and `ChatMessage`/`TaskEvent` are referenced only
from the `x-websocket`/`x-sse-item` extensions. TypeScript check
(2026-12-14): `openapi-typescript` 7.13 generates types from the spec, and a
usage file compiles under `tsc --strict`: `Project[]` list response, task
create body (with `@ts-expect-error` proving `title` is required and
`priority` is the enum), path params under Dart names, optional query,
problem error body. Field docs come through as JSDoc.

Typed TypeScript stream helper (done, session 3): `example_web/src/
rest_streams.ts`. `readEvents<T>(path, {query, token, signal})` is an async
generator over fetch-streamed SSE (handles `: ping` comments and multi-line
`data`); a non-2xx response throws `RestStreamError` with the problem.
`RestSocket.open<In, Out>(path, {query, token, onMessage})` sends the
`{"token": …}` first message, queues sends until open, and exposes `closed`
(code + reason) and `RestCloseCode`. Paths and query params are typed from
`paths` (checked with `@ts-expect-error` cases: unknown path, unknown query
key, missing required `room`); item types are generic, because
openapi-typescript ignores `x-sse-item`/`x-websocket`. The demo page follows
the open project's task events and has a chat box. Checked in Chrome: a task
created with curl arrived live; a chat message echoed with its sender;
joining without a token closed with 4401, leaving with 1000. The demo page
moved from `/web/app` to `/app` (see above).

Streams default to WebSocket (session 3, later): see "Method → route
conventions". `@Sse` added to `annotations.dart`; `RestMethod.isSse` /
`isWebSocket`; send-only WebSockets use `runWebSocket<Never>` with
`receivesMessages: false`. Fixture: `liveChanges` is `@Sse`, new send-only
`ticks`; bad fixture: `notAStream`, `talk` (13 errors). Example
`LiveRest.events` is `@Sse`. Generator 25 pass, live 14 pass. Not covered by
a live test: the send-only WebSocket's 4400 on a client message (the example
has no send-only socket). README now has a table of contents.

The experiment's build order is complete. What remains is upstream work,
listed under "Upstream", and open issue 4. Before proposing:
1. Re-read README "Findings" against the latest Serverpod/Relic releases.
2. When `relic_io` 2.1.0 is stable, note that `dart:io`-adapter apps get SSE
   too.
3. Open the Serverpod GitHub discussion with this repo as evidence.

## How to run (example)

```bash
cd example/example_server
dart run serverpod_rest_generator      # after changing lib/src/api/**
serverpod start -- --apply-migrations
dart test test/live                    # end-to-end, against the running stack  # TUI, hot reload, embedded Postgres
# headless: serverpod start --no-attach --no-docker --no-flutter -- --apply-migrations
#           then `serverpod runner stop`
# web server (REST) on http://localhost:8182/api/v1/...
curl -H "Authorization: Bearer writer" -X POST -d '{"name":"A"}' localhost:8182/api/v1/projects
```

Postgres is embedded: `database.dataPath` in `config/development.yaml` makes
Serverpod launch its own Postgres 16 (Unix socket, data in
`.serverpod/development/pgdata`). The `host`/`port` 8190 and
`docker-compose.yaml` are unused leftovers from the template.

Tokens: `reader` (read), `writer` (read+write).

## Upstream (later)

- Relic: let `WebSocketUpgrade` select a subprotocol (`relic_io` calls
  `WebSocketTransformer.upgrade` without a `protocolSelector`).
- Serverpod: public way to create an authenticated session (SSE + WebSocket
  both use `SessionInternalMethods.createWebCallSession`).

- Fold analysis into `serverpod generate` (its analyzer already parses endpoint classes).
- Core hook to mount routes on the API server with an authenticated session.
- OpenAPI output.
- Open a Serverpod GitHub discussion with this repo as evidence.

## Publishing and the upstream discussion (written 2026-12-14)

### Steps

1. **Check related upstream work first.** Search results (not yet read in
   full) point to:
   - serverpod/serverpod PR #6016, "Generate OpenAPI 3.1 specification for
     endpoints" (open, per search). Read it before posting: if it lands,
     our OpenAPI writer should share its model-schema code, and the pitch
     should build on it rather than compete with it.
   - Issue #591, "OpenAPI support (as base or as export)", a long-running
     request.
   - Issue #2110, "Adding Prefix to a particular endpoint" (mounting under
     `/v2/` etc.).
   - Issue #1434, CORS preflight failing from Swagger UI.
   - relic issue #348, "OpenAPI / Swagger support" (planned, no date).
2. **Re-check the README "Findings"** against the latest Serverpod and Relic
   releases: `relic_io` 2.1.0 stable? `WebCallSession` request? subprotocol
   selection?
3. **Make the repo presentable:** it is already public at
   github.com/tysonlt/serverpod_rest.
   - LICENSE added (BSD-3-Clause, like Relic and serverpod_serialization; note the core `serverpod` 4.2.0 package is SSPL v1, which covers using Serverpod itself, not this code. Ask maintainers which licence a contribution should carry). The README has a "Status: experiment"
     note.
   - Add screenshots or a GIF of `/api/docs` and `/app` to the README.
   - Optional: a GitHub Actions workflow running `dart analyze` and the
     generator tests (the live tests need Postgres and `serverpod start`).
   - Do not publish to pub.dev yet. Package names and APIs should follow
     the maintainers' feedback.
4. **Open a GitHub Discussion** in serverpod/serverpod (category "Ideas", or
   whatever the repo uses for proposals), titled something like "Proposal:
   REST resources alongside endpoints (working prototype)". Include:
   - **Problem:** non-Flutter clients (web, mobile, third parties, webhooks)
     need a conventional HTTP API. Link #591 and #2110.
   - **Prototype:** the repo link, a 10-line `projects_rest.dart` example,
     the generated routes, the `/api/docs` screenshot, and the TypeScript
     demo.
   - **Design choices to discuss:**
     - folder routing;
     - conventional method names;
     - WebSocket by default, with `@Sse()`;
     - first-message auth for WebSockets;
     - RFC 9457 errors;
     - `RestResponse<T>`;
     - REST kept out of the Dart client.
   - **The feature requests below,** each small and separable.
   - **The question:** would they take this as a core feature, as an
     official module, or only the hooks so it can live outside the core?
5. **Afterwards:** link the discussion from the README, and turn agreed
   items into issues or PRs one at a time.

### Feature requests for Serverpod (to make this streamlined)

1. **Public authenticated-session API.** Expose
   `createWebCallSession` (or a `Session.forRequest(request)`) so
   long-lived streams can outlive the request's session. This removes our
   only implementation import.
2. **Web sessions carry the request.** `WebCallSession` should pass its
   `Request` to `Session`, so `session.request` works in web routes.
3. **A public way to register a group of routes**, e.g. a `RouteGroup`
   base class with only `injectIn`, or a default `handleCall` on `Route`.
   This removes the throwing `RestRoutes.handleCall` stub (open issue 4).
4. **A code-generation hook in `serverpod generate` / `serverpod start`.**
   Run extra generators, or a REST generator in core, in the same analysis
   pass and the same watch loop. Today hot reload did not pick up
   regenerated routes together with runtime changes.
5. **Public model loading in `package:serverpod_cli/analyzer.dart`.** We
   now use the CLI's analyzer through implementation imports of
   `ModelHelper`/`ModelSource` and `CommandLineExperimentalFeatures`, which
   `GeneratorConfig.load` reads as a CLI global and which must be
   initialised first. Ask for one public call (server dir → resolved
   definitions, modules included) with no CLI global state. Loading also
   requires a client package, so the test fixtures carry stubs.
6. **Mount REST on the API server** (port 8080) as well as the web server,
   with shared CORS handling (#1434).
7. **Relic:**
   - WebSocket subprotocol selection (enables token-in-subprotocol auth);
   - `relic_io` 2.1.0 stable (SSE for apps on the `dart:io` adapter);
   - relic#466 (`relic_native` logs a client disconnect as a handler
     error).
8. **Shared OpenAPI schema code.** If PR #6016 lands, a reusable "model →
   JSON Schema" function that REST, RPC and modules all use.
9. **Relic: 501 for unknown methods.** `QUERY` and other unknown methods
   get a 400 before routing (Schemathesis ST204); RFC 9110 suggests 501.

### Serverpod's model analyzer (looked at serverpod_cli 4.2.0)

**What's public.** `package:serverpod_cli/analyzer.dart` is a public
library that exports:
- `SerializableModelAnalyzer` (`extractModelDefinition(ModelSource,
  GeneratorConfig)`);
- the definitions: `ClassDefinition`, `ModelClassDefinition`,
  `ExceptionClassDefinition`, `SerializableModelFieldDefinition`,
  `EnumDefinition`;
- `GeneratorConfig`.

Its `analyzer` constraint (`>=10 <14`) is compatible with ours.

**What the definitions give.** Per field: `scope` (all / serverOnly / none),
`hasDefaults`, `defaultModelValue`, `documentation`, `isRequired`, the
relation, and the resolved type. Per enum: `serialized` (byName / byIndex),
`documentation`, and `properties` (enhanced enums).

**What's missing.** `ModelSource` and `ModelHelper.loadProjectYamlModelsFromDisk`
live in `src/`. We use them through implementation imports (session 4),
with a dependency on the whole CLI package. Hence feature request 5.

**Gaps it exposed in our old `.spy.yaml` reader (all fixed in session 4 by
switching to the CLI's analyzer):**
- `scope=none` fields are not skipped. They are never serialized, but the
  spec lists them.
- Inherited fields (`extends:` models) are missing. `_model` reads only the
  class's own `element.fields`.
- Models from modules and shared packages (e.g. `serverpod_auth`'s
  `UserInfo`) are not indexed, so their schema is `{}` with a warning.
- `isRequired` on nullable fields is ignored. This is probably right for
  JSON, since the value may still be null.

`scope=none` is skipped by code (`scope != all`) but has no test case: a
`scope=none` field needs a table column, so an example would need a
migration.
