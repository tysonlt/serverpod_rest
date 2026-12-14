# CLAUDE.md — serverpod_rest

Experiment: REST resources for Serverpod 4.2.0, declared in `lib/src/api/**/*_rest.dart`,
served by the same process, kept out of the generated client. Intended to be
generic enough to propose upstream to Serverpod.

**Start here:** read [`docs/plan.md`](docs/plan.md). It is the single source of truth.
Its "Status", "Open issues" and "Next steps" sections say exactly where work stopped.

## Layout

- `packages/serverpod_rest/` — runtime (`RestEndpoint`, annotations, `runRest`, `runSse`, `RestRoutes`).
- `packages/serverpod_rest_generator/` — analyzer-based CLI generator (stub so far).
- `example/example_server/` — Serverpod example using the above; ports 8180/8181/8182, Postgres 8190.
- `example/example_client/` — generated client (must never contain REST classes).

Root `pubspec.yaml` is a pub workspace: run `dart pub get` at the repo root.

## Rules

- Keep the plan in `docs/plan.md` updated as work progresses; no other copies.
- Do not commit. The user reviews diffs first.
- Every class and method gets a `///` doc comment.
- Simplest readable solution; no workarounds or hacks (e.g. no SSE padding).
- Nothing here may depend on Safe Signal code.
