# Changelog — altek-context kit

All notable changes to this kit. Generated projects record the kit version in their
`ai-context/INDEX.md` footer (`Generated with altek-context v{{KIT_VERSION}}`).

## 3.12.0 — 2026-12-12

The mobile state-management default is reversed, on the owner's decision of 12 December 2026: every Flutter app of
ours uses flutter_bloc, so a generated app must read like the others. A worker that planned a new app with the old
default chose Riverpod.

- **Default `mobile.state` is `bloc`** (flutter_bloc + get_it/injectable); `riverpod` stays a supported choice, taken
  only when the owner asks. Changed in ORCHESTRATOR §Mobile interview M2 and the template table, PLACEHOLDERS
  `{{STATE_MGMT}}`, DISCOVERY's condition-key table, `templates/mobile/README.md` and the root README. Every
  template doc already carries both IF blocks, so no doc body changed. Mode A is unchanged: an existing repo keeps
  what its code uses.

## 3.11.0 — 2026-12-12

A SYNC harvest of the generic Flutter rules of a shipped consumer app into the mobile template, on the owner's
decision of 12 December 2026: architecture, core, standards, UI, development and the worked example were read; the
app's feature, API and environment docs stayed out. Most of its rules were already in the template; what moved is
what its newer slices proved and the template lacked or stated more weakly. The app is not in
`catalog/registry.json`, so no `lastHarvest` moved.

- **`templates/mobile/core/standards/request-pacing.md` (new), generated as `standards/request-pacing.md`:** how often
  a repeatable request may leave the app. `RefreshThrottle` (one at a time, none within 3 s of the last one's end),
  `ToggleSync` (the state flips on every tap, one request for the settled value after 350 ms, nothing when the taps
  cancel out, rollback to the server value), `PagingBackoff` (a failed next page re-triggers after 2 s doubling to
  30 s, or `Retry-After` when longer), `parseRetryAfter`, and polling only while the screen is active: every route up
  to the root on top, its branch selected, the app resumed — `ModalRoute.isCurrent` alone is true in a hidden tab.
  INDEX item 15 (later items renumbered) and a routing row; MANIFEST row.
- **Sheets in the tab shell:** `showAppSheet` opens on the root navigator and a sheet or dialog pops with its
  builder's context (`screen-anatomy-and-patterns.md` HARD RULE, `component-system.md`). On a branch navigator the bar
  stayed tappable and the screen's context popped the screen instead of the sheet.
- **Auth modes (`session-and-auth.md` §401 decision table):** credential submissions are `skipAuth`, never
  `authOptional`, and never resent — the resend spent one of the server's lockout attempts per tap; an optional-auth
  retry needs a request that carried `Authorization`; a new `anonymous` mode for CDN-cached public reads, because a
  bearer token turned every poll into a private, uncached answer.
- **Errors and uploads:** `ServerFailure.retryAfter` for 429 and 503; `HttpException` (connection closed before the
  full header) maps to `NetworkFailure` (`error-handling.md`). `upload` takes `FormData Function() buildForm` and the
  401 retry sends a fresh form, since dio sends a `FormData` once (`networking.md`). `examples/api-client.md` follows
  all three; its mapper had also sent `HandshakeException` to `UnknownFailure`, against the standard.
- **Shell chrome:** the offline banner hands its child `MediaQuery.removePadding(removeTop: true)`, or every screen
  doubled the status-bar inset (`notification-and-feedback.md`); `ForceUpdateGate` covers the child instead of
  replacing it, so the router's `Navigator` and the screens' state survive a maintenance window (`app-startup.md`).
- **Caching, accessibility, testing:** a `CacheKey` variant hashes every input of the source call, locale included
  when the server localizes (`repositories-and-caching.md`); an action drawn twice across a collapsing header is out
  of hit testing, focus and semantics below 50 % (`accessibility.md`); mocktail stubs name every named parameter, and
  day-grouping tests also run under two far `TZ` values (`testing.md`).
- **Propagation:** `ai-rules.md` (pre-flight and reuse rows, view-model and screen checks, two mistakes),
  `feature-checklist.md` (view model, screen, endpoint auth mode, mutation), `pitfalls.md` (five traps; the Tests
  section moved above the network one so a pruned auth-only entry leaves no numbering gap), `state-management.md`,
  `background-and-lifecycle.md`, `project-structure.md`, the template README.
- **Held for a person, not moved:** a text-scale clamp at 1.3 with width-proportional sizing and `AutoSizeText`
  (against the template's 2.0× rule); a static palette that branches on brightness (against `ThemeData` as the single
  token source); poll timers owned by the screen widget (the template keeps them in the view model, which now gets
  `setActive` from the screen). Stayed as one app's: a cap of five detail pages across tabs (the template's `go()`
  default keeps the stack equal to the location), collapsing-header sliver internals, a centre button standing over
  the bar, reels-style detail paging, a missing-glyph trap of one font, provider-text mojibake repair.
- **Existing repos:** add `standards/request-pacing.md` and its INDEX row; re-read the changed rows of
  `session-and-auth.md`, `error-handling.md`, `networking.md` and `screen-anatomy-and-patterns.md`; a repo with
  `showModalBottomSheet` calls under a `StatefulShellRoute` routes them through `showAppSheet`.

## 3.10.6 — 2026-12-08

The `calm-console` style follows `@altek/ui` 3.68.0, whose console look turns from blue to ALTEK's orange: the
coordinating session's path A for the ALTEK DLP panel (7 December 2026), on the founder's request for the company's
colour in its panels.

- **Interaction:** links and the focus ring take the brand's hue deepened to a tile (`#A94F24`, dark `#D5774D`), no
  longer one interaction blue. The rule "at least 30° of hue from the danger hue" becomes "at least 0.07 from the danger
  colour in OKLab": the tile sits 14 to 17° of hue from the danger reds, yet 0.071 and 0.087 away once lightness and
  chroma count. Where the tone reads under 3:1 against the body text (2.66:1 on dark), a link inside a sentence is
  underlined.
- **Selection:** a neutral tint with a 2 px leading line in the same tile, 4.60:1 on the tint in both themes, so the
  line carries the selection alone. The recipe gains `--sp-select-edge` and `--sp-interaction`.
- **Charts:** the brand's mark leads as the first series and a blue comes second; a status colour still never becomes a
  series. The anti-patterns name a link or focus ring in the vermilion itself, and a selection told by its tint alone.
- **Existing repos:** nothing to regenerate. A panel on `@altek/ui` ≥ 3.68.0 with the console look carries all of it; a
  hand-built one sets the two new tokens and underlines its links inside sentences.

Two kit-side folders. Neither is a template, neither changes a generated tree, and the kit version does not move: the release that carries them takes this entry under its number.

- **`knowledge/`:** sourced research behind three designs that are about to be made, a password vault inside the platform, a database area and a deploy pipeline. One narrow subject per note, seven fixed sections, every fact tagged `[V]` (read in the primary source on the note's date), `[S]` (secondary only) or `[D]` (our inference), numbered sources, at most 300 lines; briefs draw only on notes. A note is evidence, never a rule: a rule still reaches a template through `SYNC.md`, whose Observed gate a standard does not satisfy. Contract and index: `knowledge/README.md`.
- **`fleet/`:** the record of our own hosts, in Turkish, moved here from the desktop operations tool's repo so that every project reads one copy. `hosts/<host>.md` is generated from read-only measurements and is never edited by hand; `SERVER_CONTEXT.md` holds decisions, incidents and procedures; `REFRESH.md` is the one way to measure again, and says whose permission each host needs. The folder is the one exception to "never a host" (`META_RULES.md` §7) and holds no secret.
- **Neither leaves with the kit:** `.gitattributes` marks both `export-ignore`, and README §Usage now places the kit with `git archive`. A plain copy would carry both folders into the target repo.
- **Self-check, new section "kit-side folders":** each folder has its README and its `export-ignore` line; no template, catalog doc or tool names either folder; every note and brief has its dated header, its sections in order and its cap, and is linked from the index; no note names a host or a private name; no routable address written under `fleet/` appears under `knowledge/`, `templates/` or `catalog/`; nothing under `fleet/` has the shape of a secret, reported by place and never printed.
- **Measured, not assumed:** the first measurement found things the hand-written record did not say (its §28 lists them), and two places where a probe's own output misled: a session option the probe forces was reported as the cluster's setting, and a byte total printed with `%d` stopped at 2^31−1 under `mawk`. Both are now written as what they are (`fleet/REFRESH.md` §Bilinen tuzaklar).

## 3.10.5 — 2026-12-02

The altek-ui lane names `@altek/ui` 3.59.0 and 3.60.0: a console's figure strip and density, and the one-row filter
toolbar, from the ALTEK DLP panel's redesign.

- **`catalog/lanes/altek-ui/easy-to-miss.md`:** `MetricGrid variant="strip"`, `KpiCard failedFigure="word"`,
  `SparklineSvg` (a KPI's line without Recharts), `DataTable selectionLabel` and `frame={false}`, `DetailPageSkeleton`
  `summary` and `aside`, `FilterBar layout="inline"` with `end`, `removeLabel` and `FilterField.required`.
- **`components.md`:** `SparklineSvg` in the chart family. **`examples/admin-users-page.md`:** the bulk bar's sentence
  through `selectionLabel`.
- **Existing repos:** nothing to regenerate. The `calm-console` style already states this density (rows 40 and 32,
  controls 32, shell 232 / 56, one strip of figures, one row of filter chips); on `@altek/ui` ≥ 3.59.0 its console look
  carries it.

## 3.10.4 — 2026-11-30

A sample-data mode for every admin panel, from the ALTEK DLP panel's fixture mode at the founder's request; `@altek/ui`
3.58.0 ships its parts.

- **`templates/frontend/profiles/admin/sample-data-mode.md` (new), generated as `development/sample-data-mode.md`:**
  every admin panel runs, on its development server only, on a fake transport that answers the API client with real
  `Response` objects, under a strip that says the data is not real and picks the role, the scenario and the theme. Nine
  scenarios every panel has, five of them played by the transport. Never in a production build: a dynamic import inside
  the build-time development flag, and a build-only fence. Screenshots and browser proof are taken in this mode.
- **Wiring:** MANIFEST and INDEX (read before the preview bench; items from 90 renumbered), the admin PR gate in
  `core/dev-workflow.md`, the scenario matrix's switch, the bench's See also; the altek-ui lane names the kit's parts.
- **Existing repos:** an admin panel without the mode adds it before its next screen; regenerate, or copy the doc to
  `ai-context/development/` and add its INDEX row.

## 3.10.3 — 2026-11-30

`calm-console` brought in line with `@altek/ui` 3.57.0's `console` look, its first implementation:

- **Type:** the company's one Inter, as the kit ships it: the variable `wght` axis only, no optical size and no
  stylistic sets (`ss01`, `ss02` dropped); `tnum` in tables. Codes and IDs whose characters must not be confused are set
  in JetBrains Mono.
- **Navigation:** the active item keeps a 2 px leading bar in the brand's vermilion, 3:1 on the row: state reads by
  shape as well as colour (no longer «no edge bar»).
- **Existing repos:** nothing changes unless a repo picked the style in 3.10.2.

## 3.10.2 — 2026-11-30

A new design style from the ALTEK DLP panel's redesign (that product's decision K47): `calm-console`, a quiet console for
screens that carry semantic colour.

- **`templates/frontend/design-styles/calm-console.md` (new):** near-neutral greys from the brand's ink, hairline
  structure, ink actions, the brand hue only as a state mark (the active navigation icon, the selected tab, a switch's on
  state, the current step), one interaction hue for links and focus at least 30° from the danger hue, four severity steps
  and a health green, charts on their own ramp. Choose it for security, monitoring, compliance and incident consoles, for
  operators who are not specialists, and for any brand whose hue sits within 30° of the danger hue; refuse it for
  brand-led surfaces.
- **`_catalog.md` and `ORCHESTRATOR.md`:** its shortlist rules, its suitability row, a worked pick, and its row in the
  style table. The README counts 17 styles.
- **Existing repos:** nothing changes unless a repo picks the style.

## 3.10.1 — 2026-11-17

A read of `altek-crm`'s generated rulebook found five places where the backend docs disagreed with each other or with the kit's own code. The code wins each time. No code changed: the core modules and `tool/lab` already run what the docs now say.

- **Display name in a command:** `{{PROJECT_NAME}}` may hold a space, so `/etc/Acme CRM/prod.env` and `pm2 reload Acme CRM-web` broke when copied. A path, process, service or host name takes `{{PROJECT_SLUG}}`: `environments/prod.md`, `architecture/process-roles.md`, `architecture/multi-tenancy.md`, and `logging/observability.md`, whose `service.name` is now the logger's `{{PROJECT_SLUG}}-backend`. `tool/selfcheck.sh` fails on `{{PROJECT_NAME}}` written against `-`, `/`, `_`, `@` or a `.` inside a name; on 3.10.0 it finds all 13 lines. The other templates use the name only as words.
- **PostgreSQL 18:** `operations/docker.md` and `development/testing.md` said 16; the backend README, the lab and the hosts run 18. The compose volume moves to `/var/lib/postgresql`: from 18 the image keeps its data in `18/docker` under it, and its entrypoint refuses to start with anything mounted at the old `.../data`, an empty volume included (read from `postgres:18-alpine`, 18.6).
- **Mail env:** `environments/dev.md` said `SMTP_HOST` and `SMTP_PORT`; the code's are `MAIL_*`. `MAIL_FROM` is a bare address, since the schema's `z.email()` refuses `Name <address>`; `MailService` sets the display name (`infrastructure/email.md`).
- **Process model:** the docs had three tiers (`web`, `ws`, `jobs`) switched by `ENABLE_HTTP`, `ENABLE_WS`, `ENABLE_SCHEDULERS` and `ENABLE_WORKERS`, a `mixed` dev role, `#core/process/role` and `HEALTH_PORT`. The code has none of them: it has `PROCESS_ROLE`, `api` or `worker` with no default, one root module per role, and a worker whose loopback listener on its own `PORT` (default `HTTP_PORT` + 2) serves `/health`, `/ready` and `/metrics`. `architecture/process-roles.md` is rewritten to that, and `environments/prod.md`, `environments/dev.md`, `operations/docker.md`, `operations/health-and-shutdown.md`, `architecture/domain-events-and-outbox.md`, `infrastructure/realtime.md`, `logging/logger.md` (the tag is `role`), `standards/configuration-and-env.md`, the INDEX glosses, `PLACEHOLDERS.md` (`api + worker`) and `DISCOVERY.md` follow. A `ws` or `agent-gateway` role is a row a product adds, with its entry in `PROCESS_ROLES`. Where single-process and multi-process differ, `backend.multi_process` blocks say both.
- **Scheduler switch (reversal):** `RUN_SCHEDULERS` and `ENABLE_SCHEDULERS` named one flag twice, and the code has neither. The role is the switch: the worker starts the scheduler and the api never does; a single-process backend's one process does. No flag remains (`jobs/scheduler.md`, `jobs/background-jobs.md`, `environments/dev.md`); a process that must not schedule is another role.
- **Express variant:** frozen. Its env keeps `HEALTH_PORT` and has no `PROCESS_ROLE`, and `architecture/express-mapping.md` gains that delta.
- **Held, not moved:** names the shared backend docs use and `src/config/env.ts` lacks, outside these five: `CORS_ORIGINS` (the code's is `PANEL_ORIGIN`), `JWT_SECRET` (`JWT_ACCESS_SECRET`), `CACHE_DRIVER`, `connection_limit` and `pool_timeout` (the pool is `POOL_MAX` per role), `RATE_LIMIT_ADMIN_SKIP_DEV`, and `APP_TIMEZONE`, which the jobs read. `operations/docker.md` still starts `dist/server.js` where the Nest build runs `dist/main.js`, and names a Node 22 distroless base. The .NET template passes `{{PROJECT_NAME}}` as an OpenTelemetry service name, which a space does not break. One sweep of every env name against `env.ts` is the next step, not a patch per line.
- **Existing repos:** a backend generated from 3.10.0 takes these docs and drops any local patch for the same lines; an untouched `ai-context/` regenerates. Its env files and scripts lose `ENABLE_*` and `RUN_SCHEDULERS`, every role's env file sets `PORT`, and its image probes `PORT`. A dev volume a 16 image wrote is dumped and restored, or dropped and re-seeded, before the compose file moves to 18. Code on the core modules changes nothing.

## 3.10.0 — 2026-11-05

What the first real build of the `travel-agency` family, `altek-agency`, taught. The build is still in progress and has met no real payment provider. Its first pass gave the family its model and three traps:

- **Family:** kinds are `TOUR`, `ACTIVITY`, `TRANSFER`, `STAY`, `PACKAGE`; `DepartureWindow` became `Visit` (ship, flight, stay) plus `Restriction`; a product that does not fit sinks with its reason instead of vanishing; seven rules that became fence tests. Registry: `altek-tour` is `altek-agency`, number 16.
- **Backend `openapi.md`:** a hoist must not strip a field called `id`.
- **Frontend traps:** client-boundary helpers, a display utility against a base class, Turbopack missing a new route folder; a readable hint cookie so an anonymous page view asks nothing (`profiles/ui/app-shell-ui.md`).

An independent review of that build then found real money races and a boot check that did not run. What its fixes taught:

- **The route contract fails at boot (backend):** the docs said so, no code carried it, and the build's check ran only at `openapi:export`: the export refused what the process served. New core module `examples/core-modules/route-contract.md`: `assertEndpointCoverage`, one `walkRoutes` for the check and the builder, `trackRoutes`, the `src/main.ts` that runs the check after `app.init()`, and the `check:endpoint-coverage` script. A new rule refuses a write under a `DANGEROUS_PERMS` key without `@RequireReauth()`, and the document marks `x-permission` and `x-reauth`. `@RateLimit` now exists in code: a doc required it and nothing wrote it. `abortOnError: false`, because Nest's default is `process.abort()`, silent under `logger: false`.
- **A reset token never enters the outbox:** the handler mints it and it leaves only in the mail. One reset mail per address in 15 minutes, with the same answer either way (`security/account-flows.md`, the `token-redaction` fence). `#core/security/attempts` carries the lockout the docs described; `USER_LOCKED` was named by a doc and absent from the error catalog. **Reversal:** the window runs from the first hit and is no longer sliding, since the same counter holds the reset cooldown and a sliding one lets anyone keep it shut by asking again.
- **Row locks:** every path that writes money or a state from what it read takes the row's lock first and reads under it (`database/transactions.md`, `patterns/state-machines.md`, `integrations/payments.md`). The new `row-lock` fence is proven red by taking the lock out (`development/fence-tests.md` §Race fences).
- **Refund row, `travel-agency`:** `PROCESSING` is the single-sender claim, `FAILED` holds its place in what a payment can still return, `VOID` is closed by a person, an unanswered call stays `PROCESSING`, money taken by hand goes back by hand (`domain/catalog-and-booking.md` §Refund row). The generic half, one sender and no answer is not a no, is `integrations/payments.md` §Refund order. It ran against a stand-in provider only. The family's state line lost `CART` and `REFUNDED`, which the build never had, and took `EXPIRED`.
- **No press is lost (frontend):** a press that arrives while the data it needs loads holds, and fires on the answer (`core/write-safety.md`, the PR gate). "Book now" before the price answered did nothing.
- **Not carried as built:** the build's lock is `FOR UPDATE`, against this kit's own rule; the kit keeps `FOR NO KEY UPDATE`, and the lab now measures both. The build's counter calls `INCR` and `EXPIRE` apart, so a crash between them leaves a key with no TTL: the kit's is one `MULTI`. The build proves its contract by building the whole document at boot; the kit's check reads metadata only, so a boot does not depend on the docs toolchain. The builder itself stays with the first build.
- **`tool/lab`:** `main.ts` now comes from the docs, so the lab boots what a product copies. New stages: the route contract, a violating controller per rule and its twin, then the real entry refusing a route with no marker and serving a clean app; the counters against Redis and with Redis stopped; the row lock with its twin and its deadlock; a held press in Chromium, with `if (loading) return` as its twin. A tree older than these docs runs without those stages, and the run says so. Now 82 behaviour checks, 17 on the contract and 15 on the counters; 210 in Chromium.
- **Existing repos:** a backend on the core modules takes `route-contract.md`, calls the check from its entry, and fixes what the boot refuses, `@Public()` routes with no budget first. A repo with lockout or reset code takes `attempts.ts`, moves any token out of its outbox payloads, and adds `USER_LOCKED` to its client's error map. A path that writes money or a state from a read gets the lock and a fence, in that order, and the fence is run once with the lock out.

## 3.9.0 — 2026-11-04

The kit's code ran for the first time. Before this, nothing in it had been compiled: the docs were read, generated and parsed, and they passed everything. Generated from the kit and run against real PostgreSQL and Redis, the backend crashed at boot on one import order and misread every Prisma 7 error; the panel examples could not compile on the kit they were generated for. Both proofs now live in `tool/lab/` and run with one command.

- **`tool/lab/` (new):** `run-backend.sh` generates a tree, copies each code block to the path its doc names, compiles it strict, boots it, and runs 78 checks against PostgreSQL and Redis, then every module as the first entry, Redis down, PostgreSQL down, production mode, five bad environments, the dev runner and Vitest; `--variants` adds seven key sets, `--tree` takes a generated product's own tree. `run-frontend.sh` does the same for the lane's example pages: compile, build, and 201 checks in Chromium. Not covered, and said so: rate limiting, the audit chain, the outbox relay, the scheduler, queues, file storage and mail on the backend; other browsers, the dark theme and the kit's shell on the frontend.
- **Boot crash:** `logger.ts` took a constant from the query-logging extension, which imports the logger. A process entering through `#db` died with a `ReferenceError`; the API's own import order hid it. The numbers moved to `#core/logging/thresholds.js`.
- **Prisma 7 errors:** on the pg adapter `meta.target`, `meta.code` and `meta.field_name` do not exist, and raw SQL answers `P2010`. A duplicate answered no fields, raw SQL's 23505 was a 500, and a raw serialization failure or deadlock was never retried. New `#db/failure.js` is the one reader; `CONSTRAINT_FIELDS` names the public fields, so a column or constraint name never reaches a client.
- **Cache key:** the `JSON.stringify` replacer dropped every nested value, so two different filters shared one entry and answered each other's data.
- **New canonical code:** `db-extensions.md` (soft delete and query logging) and `tokens-and-reauth.md` (signed tokens through `jose`, `ReauthGuard`). The soft-delete rules were measured in a shipped product: `await` inside `withDeleted`, `findUnique` filtered, `delete` refused, because an extension never receives the transaction's client. `README.md` now names what has a contract and no code yet.
- **Replay (reversal):** the interceptor said `reference` and the standard said `full`; the standard won. A route carrying a person's words declares `replay: "reference"`, and the client reads `Idempotency-Replayed`.
- **Stack, measured:** NestJS 12 is the base, 11 being `legacy` on npm; 11 still passes. TypeScript is pinned to 6.0: the code compiles on 7, but `@swc-node/register` and `typescript-eslint` refuse it and `npm install` fails. `prisma@latest` was an 8.0 release candidate beside `@prisma/client` 7.10: pin both to one version. `FastifyAdapter`'s `trustProxy` is a hop function, which NestJS 12 types and 11 accepts. Vitest needs `oxc.decorator` for a class decorated in a test file; the tsconfig flags alone are a `SyntaxError` there.
- **Frontend against backend:** the client sent `sort=-createdAt`, the API takes `sortBy` + `sortOrder` and drops an unknown param, so lists came back unsorted with no error. Form errors read `details.fields` as a map; the API sends `fieldErrors`, so a server's field error never reached its field. Every 401 refreshed the session, so a mistyped password ended it: only `TOKEN_EXPIRED` and `TOKEN_MISSING` renew now, a rotated cookie is not rotated twice, and a second tab's `REFRESH_TOKEN_STALE` waits.
- **Lane `altek-ui`, example pages:** six new docs replace the template's on this lane, in the kit's real components; the template's imported from `@/components/ui` and named things the kit lacks (`KpiTile`, `SectionCard`, `FacetFilter`). `kit-list-params.md` is the hook the package does not ship, with a measured trap; `kit-components.md` maps the standards' generic names to the kit's; `kit-pitfalls.md` lists eight gaps measured at v3.39.0. A lane may now replace an `examples/` doc in place, and the tools check it.
- **One set of names:** the standards said `zPagination`, `zSort`, `zUuidParam`, `withAdvisoryLock`, `#core/validation/rules/index.js`; the code says `zListQuery`, `zIdParams`, `tryAdvisoryXactLock`, `#core/validation/rules.js`. Imports without `.js` do not resolve on NodeNext: all fixed. `{{RESOURCE_UPPER}}Dto` printed `CONTACTDto`; a type name takes `{{RESOURCE_CLASS}}`.
- **Validation:** check 1d refuses an instruction to the generator in a doc the project reads (`database/orm-models.md`, `queues/architecture.md`, `jobs/background-jobs.md`, now rewritten; a product states one queue posture); check 2b refuses a doc listed twice in the INDEX.
- **Existing repos:** a repo on these core modules moves `SLOW_QUERY_MS` out of the extension first, because that one crashes, then takes `#db/failure` and the cache digest. A client reading `details.fields` or sending `sort` changes with its API. The stack moves are for a new repo; a running NestJS 11 needs nothing.

## 3.8.3 — 2026-11-04

`@altek/ui` v3.39.0 read into the lane, from the tag and never a working tree: `git diff v3.38.0 v3.39.0`, contrast from the tag's `tokens.css`, the tile and ink formulas evaluated as written, all six rows of the kit's table matching. The kit's axe and badge counts are its own, on its catalogue, in Chromium only; no consumer has run this tag.

- **Closed:** `--brand-tint` and `--control-lift-brand` now follow `--brand`, so the row saying "re-declare both" left the Components table of `pitfalls.md`. A new section, `Closed at v3.39.0`, says what a bump deletes and what its tests notice: those two, the badge's minimum, the scroll stop, CodeBlock's marked line, AssistantPanel's diff header, and the DOM of ChatPanel, ChatComposer, AppointmentBlock and RecordDetail's pin.
- **Nine members:** `LANE.md`, `design-language.md`, `core/ui-kit-consumption.md`, `catalog/looks.md`. `brandContrastReport` prints twelve rows. The ink is held against the tile too: 4.5:1 in light, 3:1 in dark, where the tile carries a glyph only. Over 18,000 seeds the light formula reads 4.54:1 at worst unrounded, and rounded to 8 bits 13 seeds fall just under 4.5, to 4.49; dark reads 3.39:1 at worst. `deriveBrandRamp` darkened 490 of 735 light inks on a sweep, by 1.07:1 at most, with all twelve rows passing; the teal and every dark ink stayed.
- **New in the lane:** a local scroll box takes `useScrollStop`, proved by a browser probe because jsdom lays nothing out; `PopoverBody scrollLabel`; and a pitfall, a `.grid` icon box has a min-content of 0. Badge moved. Button's two icon boxes are still `grid` at this tag, and the lane says so.
- **Corrected, older than this release:** `LANE.md` said a minor leaves defaults unchanged. v3.38.0 and v3.39.0 both list changed defaults in their tag's body.
- **Contrast:** no measured row moved from v3.38.0, and `--brand-ring` is still a hex, so `tool/measure-contrast.py` still measures the ring: 3.38:1 at worst on the light grounds, 3.65:1 on the shell. `--brand-tint` prints `computed` in both themes. The tool did not change.
- **Existing repos:** a repo on this lane moving its pin to v3.39.0 takes these docs, deletes its `--brand-tint` and `--control-lift-brand` re-declarations and re-runs its contrast test; a Tab walk over a read-only table that scrolls gains a stop, and a hand-built `BrandRamp` needs `brandTint`. A repo that stays below it keeps re-declaring both.
- **`registry.json`:** `altek-ui`'s `lastHarvest` moves to `023a930`; the packages' `uiKit` values stay. The answers example in `tool/README.md` pins v3.39.0.
- **Held for a person, not moved:** `templates/frontend/core/accessibility.md` has no line that a box which scrolls must be reachable without a pointer. The lane says it through the kit's hook; the rule is wider than the lane, and a template rule reaches every frontend.

## 3.8.2 — 2026-11-04

The owner's decision on what 3.8.1 held for a person, and the small lines beside it. No code met this: `@altek/ui` measured the ring on its catalogue, and no consumer has run it yet.

- **Focus contract (frontend, reversal):** `core/state-vocabulary.md` made a two-part halo the focus indicator of every frontend, against its own 3:1 line and against `core/accessibility.md`, which already drew an outline. It is now a 2 px opaque ring, drawn as an `outline` two pixels off the control, and a control with its own treatment writes `outline-color: transparent`. The kit left the halo at v3.38.0 for measured reasons: 1.28:1 on white, and as a `box-shadow` it lost to every shadow utility, 402 of 3,169 focusable catalogue elements with no indicator. The report that a hard outline read as selection stays on record: tune the ring's colour, never its alpha. Text entry and rows keep their own treatment.
- **Eight brand members:** `core/ui-kit-consumption.md` and the `catalog/looks.md` row now count `--brand-ink`, and the floor for words is measured on it.
- **`tool/measure-contrast.py`:** with a `--brand-ink` in the file, `--brand` is measured as a fill, 3:1 on `--surface` as the kit holds it, and the ink is named as not measured when the browser computes it; without one, the row stays as it was, for a style pack or an older tag. `--members` prints a member the browser computes in both themes as `computed`, where it used to drop the row. `--brand-soft` no longer claims the icon tile; `--brand-tint` does.
- **Lane `altek-ui`:** `design-language.md` and `design-values.md` follow; the empty `## Generate less` heading left by 3.8.0 is gone from `pitfalls.md`.
- **Existing repos:** `standards/state-vocabulary.md` is a delta by hand. A product whose base layer draws its ring with a shadow measures it, moves to the outline and changes the doc in one change. On `altek-ui` the bump to v3.38.0 does the first half.

## 3.8.1 — 2026-11-04

`@altek/ui` v3.38.0 read into the lane, from the tag and never a working tree: `git diff v3.37.0 v3.38.0`, contrast from the tag's `tokens.css`, the ink formula evaluated as written. It closes all four accessibility bridges 3.7.0 allowed. The kit measured them on its catalogue, in Chromium only; no consumer has upgraded yet.

- **Bridges closed:** touch floor (`--touch-floor`), word colour (`--brand-ink`, which `text-brand` now paints), focus ring (an opaque `--brand-ring` outline, `#17A2C3` to `#0788A5`, 2.45:1 to 3.38:1 on `--surface-2`; the old halo read 1.28:1 on white), DataTable card (`meta.card`). `pitfalls.md` says for each what the kit does now, what a bump deletes and what stays the product's. The rule for a new bridge stands.
- **Pitfalls:** nine rows left the Components table (DateRangeField, SelectControl, Toaster, CommandPalette, SecretField and `generateSecret`, EmptyState `no-data`, SensitiveFieldReveal, KanbanBoard text, DefinitionList). A new section, `Closed at v3.38.0`, lists what a bump deletes, and `easy-to-miss.md` takes the new props. DataTable under width pressure and Pagination are rewritten: the table cuts to fit, and `onSizeChange` is one call. New: `--brand-tint` joins `--control-lift-brand` as a member the ramp leaves alone.
- **Values:** eight derived members, twelve brand tokens; a Focus row; the coarse-pointer density; the 44 px floor among the non-negotiables. `next-consumption.md` is re-read at the tag, and says its lab build ran at v3.37.0.
- **Corrected, older than this release:** plain `--warning` reads 4.71:1 at worst at both tags, not 4.10:1.
- **Existing repos:** a repo on this lane moving its pin to v3.38.0 takes these docs and deletes its bridges in the same task. A test with `getByRole("textbox")` on a DateRangeField breaks, and under a coarse pointer controls and rows are 44.
- **`registry.json`:** `altek-ui`'s `lastHarvest` moves to `a4e7826`; the packages' `uiKit` values stay.
- **Held for a person, not moved:** `templates/frontend/core/state-vocabulary.md` still makes the two-part halo the focus contract of every frontend, against its own 3:1 line. Reversing it is a template decision; until then `design-values.md` says how this lane reads it. `templates/frontend/core/ui-kit-consumption.md` lists seven brand members. `tool/measure-contrast.py` gives `--brand` the role of ghost button text and prints no `--brand-ink` row, which it cannot compute; `design-language.md` says so in words.

## 3.8.0 — 2026-11-04

What a first real generation, `altek-crm`, found: the house default was a mapping table on top of Express docs, the kit held two truths, and the generator and half the validation lived in a scratch folder. The trial proves structure; no rule here has met code yet. A TypeScript parse of the backend samples found no damage from the conditions (143 blocks in the CRM tree; the 4 that do not parse are excerpts), and nothing was type-checked.

- **Backend, NestJS is the base (reversal):** the rulebook is written in Nest terms: guards, interceptors, `@Validated`, `@Ctx()`, `@Returns`, helpers that return, the SWC runner. 86 docs changed, eleven of them rewritten. `architecture/nestjs-mapping.md` keeps what is true of the framework alone. Express is a variant for existing repos, frozen at 3.7.0: `express/`, `examples/core-modules-express/`, `architecture/express-mapping.md`. An unset `backend.framework` means Nest.
- **One error vocabulary (reversal):** `Errors.unauthorized(code)` and the codes of `standards/error-handling.md`, the field is `code`. The Nest core modules had carried another set (`UNAUTHENTICATED`, `Errors.unauthenticated`) out of one project.
- **Two session models, one core module:** new key `auth.session_model`, `jwt` (default) or `server_session`. `examples/core-modules/auth-and-csrf-guards.md` carries both, and step-up or reauth, behind conditions; the guard chain is written from the keys, so a product without RBAC does not list `PermissionGuard`.
- **New keys and tokens:** `backend.arch_style`; `{{RESOURCE_CLASS}}` (`ContactService`, where the upper form made `CONTACTService`), `{{PROJECT_SLUG}}`, `{{ZOD_LOCALE}}`. `{{ENTRY_FILE}}` defaults to `src/main.ts`. `i18n.multi` means interface locales; multilingual data is not it. `modules.search` has no doc of its own, and says so.
- **Tools, new (Python 3, optional):** `tool/assemble.py` turns an answers file into a tree and has a `--self-test` over every template; `tool/validate-generated.py` runs VALIDATION's mechanical checks; `tool/measure-contrast.py` prints the contrast table from a tokens file. `tool/README.md`, a CI job. A tree that took 15 hand-written docs and 188 patches now takes 4 docs and a few lines of answers.
- **Lane `altek-ui`:** `design-language.md`, instantiated in place of a pack: seed, the chosen look's decisions, measured contrast. Overlay MANIFESTs may carry `## INDEX glosses` and `## Routing rows`.
- **Validation:** new checks for template notes, generator comments and condition keys in a project's docs. It found those keys in `backend/controllers.md`, `records-and-language.md` and the lane's `pitfalls.md`, now fixed; `dotnet`, `lowlevel`, `mobile` and `unity-game` still name theirs, as a warning.
- **One note form:** `> Template note (delete on generation): …`, 38 docs normalized. A sentence inside an old note that was a rule moved out, so generation stops deleting it. `tool/selfcheck.sh` fails an old form. An INDEX says nothing about its own pruning.
- **`crm` family:** complete defaults, its glosses and routing rows.
- **A trial's own defect:** its contrast table had been measured from the kit's working tree and labelled v3.37.0, and the focus ring in v3.37.0 fails 3:1 (2.45:1 on `--surface-2`). v3.38.0 passes; `altek-crm` now pins it. The rule: measure from the pinned tag's file.
- **Existing repos:** a Nest repo generated before 3.8.0 reads the same rules and keeps its docs; align `errorCode` to `code` if it copied the field. A repo on the Nest core modules' old vocabulary maps `UNAUTHENTICATED` to `TOKEN_MISSING` in the same change as its client's error map. An Express repo: nothing to do.

## 3.7.0 — 2026-11-04

The ten questions the 3.4.0 harvest held for a person, decided by the owner.

- **A refused write stores nothing (backend, reversal):** only a successful answer is stored for replay; a thrown error of any status releases the claim. It was "final sub-500 answers are stored", which the frontend's `core/write-safety.md` already contradicted and the two newest backends never did. `standards/idempotency.md`, both core-module examples and the .NET resilience doc follow.
- **Motion:** template numbers for interaction effects are defaults that a look may raise when the user confirms the effect by name, recorded in `standards/design-language.md`. A motion budget is judged at 95 % of travel, pinned by a solver test (`core/performance-budgets.md` §Motion budgets). Public sites get three tiers of time (`profiles/ui/reveal-and-motion.md`). The LCP HARD RULE now says "on first load", and a late hero fades in after a client navigation (`profiles/ui/public-rendering.md`).
- **Lane `altek-ui`:** four accessibility bridges allowed, each upstream first and with a delete-when: touch floor, word colour, focus ring contrast, DataTable card. A restated theme or an own shell stays out, so the look `warm-atelier` stays held.
- **Money:** new key `backend.money_minor_units`: a one-currency product may carry integer minor units in `*Minor` fields. The decimal string stays the default.
- **A visitor's own draft** may sit in `sessionStorage`, in their tab, without files or consent, cleared on success (`core/personal-data-on-screen.md`, `profiles/ui/lead-forms.md`).
- **An approved export** outranks a kit rule only as a measured row in `standards/design-source-map.md`.
- **Adapting a sibling** is a sanctioned path: numbers re-measured or removed, `adaptedFrom` in the stamp, no "Generated" in the footer (ORCHESTRATOR §Assembly, `catalog/PLATFORM_LINK.md`, META_RULES §5).
- **Names:** a legal acronym that names a statute or register stands in code as a proper noun (META_RULES §1).
- **Caps:** a domain brief is a standard doc, and long lines do not beat a cap (META_RULES §2).
- **Realtime:** one contract, raw WebSocket; the first phone client moves a backend's tier in the same change (`infrastructure/realtime.md`, mobile `core/standards/realtime.md`).
- **Existing repos:** a backend that stores refusals releases the claim on a throw, and its client drops any new-key branch after a refusal; a project with its own shell keeps it as a recorded deviation; a project on raw `ws` with another frame shape aligns before its client is generated; split any domain doc past 200 lines.

## 3.6.0 — 2026-11-04

A rulebook for the repository a host-side pull agent lives in: Bash, and only what has been proven or is marked as not.

- **Template `agent`, new (`templates/agent/`, 34 emitted docs):** the pull model and repository layout with no `package.json`; the script standard; the output contract (`result=begin` and `result=end`, key=value or one JSON, `schema`, `NA` and never 0, truncated means unknown, the host measures and never decides); parameters; probe traps and shell traps, each with the failure a live host showed; the safety scanner that also scans comments, the stub-command harness; the catalog and manifest signing as a producer sees them; exit truth; the enrollment client, poll loop, results and measurements against the backend's JSON Schemas and fixtures; threat model and masking; hardened timers; CI; examples. New condition keys `agent.gateway`, `agent.manifest`, `agent.runner`, `agent.systemd`, `agent.deploy_gates`, `agent.db_probes`, `agent.security_probes`; new tokens `{{AGENT_USER}}`, `{{CONTRACTS_SOURCE}}`.
- **Measured, because the source could not settle it:** on systemd 257 in a local container, with no server touched. systemd sets no variable that names a unit, so a finish hook reading `$SYSTEMD_UNIT` writes nothing; `%N` is not expanded in a transient `ExecStopPost`; a job's `User=` or sandbox binds its hook unless the hook has `+`; `%U` in a system unit is the manager's uid, 0, so `XDG_RUNTIME_DIR` for `systemd-run --user` is the caller's to export; `RemainAfterExit=yes` withholds the exit file on success; `systemctl stop` writes `SERVICE_RESULT=success`; a collected unit reads `Result=success` after exit 3; `RuntimeMaxSec` has no effect on `oneshot`; a `StandardOutput=append:` file is `0644`. OpenSSL 1.1.1 has no `pkeyutl -rawin`. `curl --insecure --pinnedpubkey` drops the CA and still exits 90 on a wrong pin.
- **Marked as not run:** the examples are the files that ran, in a container against a stand-in gateway, and each doc says so. Running them found a bug no read would have: `local unit="$1" file="$DIR/$unit.exit"` reported the first job's result for the second, now a row in `standards/shell-traps.md`. No real host and no real gateway has met this client. A generated repo starts with a `§Proven` table whose last column is empty. `shellcheck` was not available when they were written.
- **Out of scope, stated in the template's README and `MAINTENANCE_NOTES.md`:** the runner's write path (host write flag, operator signature, policy floor), installing on a real host, Go. All wait for a host-side runner to have run.
- **Wired in:** interview Q1 and §Agent interview, Assembly, the `CLAUDE.md` line, DISCOVERY's keys and scan section, PLACEHOLDERS, META_RULES §3, §5, §9, VALIDATION checks 9 and 12, MAINTENANCE, the `agent` scope tag in SYNC, `catalog.json`, the `Host agent` row of the `ops-platform` family and its suggested defaults, README's table.
- **Existing repos:** nothing to do. No repo has been generated from this template, and an `ops-platform` backend's docs did not change.


## 3.5.1 — 2026-11-04

A harvest of `altek-hub`, a desktop operator tool that reaches its hosts over SSH. Its Qt and threading rules stayed in the project: there is one desktop product and no template for it.

- **`ops-platform`:** new `ssh-reach` (`modules.ops.ssh`): one exit, the flags every call carries, forbidden targets, host keys never trusted on first answer, not tripping the host's own fail2ban, the ControlPath length. `monitoring-and-outcomes` learns that `is-active` cannot tell a missing unit from a stopped one, that a crash loop reads healthy when caught online, and that `crit` is not "unreachable". `measured-state`: not measured is said once per row, and a write lock has one reader and opens only on a literal `true`.
- **Backend:** stack traces pass the redactor after formatting (`logging/logger.md`); a parser of a tool's output takes a real fixture (`integrations/outbound-client.md`); the chain from the entry point is asserted link by link (`development/fence-tests.md`); an archived sealed value is re-sealed under its own kind (`security/secrets-management.md`); fail2ban stays in its default mode (`operations/security-operations.md`).

## 3.5.0 — 2026-11-04

What the platform's plan asked of the kit and the kit still lacked, minus what nothing has proven yet.

- **`modules.ops`, new:** a key set for a product that holds hosts as data: `modules.ops.registry`, `.monitor`, `.vantage`, `.agent`, `.scripts`, `.deploy`, one per part, and `modules.ops`, true when any of them is. Six backend docs in the `ops-platform` family, emitted by condition: `domain/registry.md`, `domain/monitoring-and-outcomes.md`, `domain/external-vantage.md`, `domain/agent-protocol.md`, `domain/scripts-and-command-policy.md`, `domain/deployments.md`. Each holds what has shipped and says what has not in its template note; a write to a host is not specified, because none has run.
- **Integrations, new:** `integrations/gitlab.md` (`integrations.gitlab`), `integrations/hetzner-cloud.md` (`integrations.hetzner`), `integrations/healthchecks.md` (`integrations.healthchecks`). No project has shipped these three clients, and each doc says so: the API facts were checked against the providers' docs on 2026-11-04, the client rules are a design. Corrected on the way from the source docs: listing deploy keys needs role Maintainer, not Reporter; `fingerprint` is MD5 and `fingerprint_sha256` is the one to compare; two pipeline statuses were missing and an unknown status now reads `unknown`; Hetzner names `RateLimit-Reset`, not `Retry-After`, and has no route that reports a token's permission; a firewall's `applied_to` includes label selectors; the Healthchecks UUID ping answers 200 for a wrong id, so the slug form is the rule.
- **Wired in:** interview Q7, DISCOVERY keys and scan lines, `{{AGENT_NAME}}`, `integrations/README.md` (polled, read-only), `integrations/outbound-client.md`, `jobs/scheduler.md`, `jobs/background-jobs.md`, `operations/backups.md`, `architecture/process-roles.md`, `MAINTENANCE_NOTES.md`, `development/fence-tests.md` (`provider-verbs`, `dead-man`, `forbidden-target`, `no-command-surface`), `development/ai-rules.md`, `development/feature-checklist.md`, the `ops-platform` FAMILY and MANIFEST.
- **Corrected:** a missing poll is `warn` at 2 rounds and `crit` at 3, as shipped (`measured-state.md` said `crit` at 2). An overlay row's `Condition` is part of assembly (ORCHESTRATOR, catalog README, VALIDATION). `PLATFORM_LINK.md` no longer claims a GitLab integration exists.
- **Left out on purpose:** `integrations.vaultwarden`: no vault is chosen and no doc exists. `DOC_LANG=tr`: the platform's rulebook went English, and VALIDATION check 8 already holds one language per repo. The compliance panel: planned, and its rows are one company's server rulebook. The `agent` template is its own change: first Bash, from the probes that shipped and the contracts that exist; the write path and Go only once a host-side runner has run.
- **Existing repos:** a repo with `modules.ops` docs of its own keeps them; compare them with these on its next upgrade, and fix the deploy-key role and the two status gaps if it copied them.

## 3.4.0 — 2026-11-04

A harvest of the four projects outside `altekcs/`: a sessions backend and panel, a live brand site with its panel, a second install on the same engine, and a polyglot trading repo. Rules they wrote by hand moved in, and several corrected kit rules that were wrong.

- **Catalog, new:** families `session-studio` (in-build; `credit-ledger`, `session-lifecycle`, `progress-records`) and `brand-showcase` (proven by one live install; `showcase-catalog` under `product.priced_catalogue`); look `dark-gallery`; lane doc `next-consumption` for `@altek/ui` on Next; `trading` named in §Slots. `altek-stock` stays `family: null`: no screen shipped.
- **Backend, new:** `standards/external-clients.md` (`backend.external_clients`: coverage audit, version and maintenance gate, operation docs as a gate), `security/consent-gates.md` (`modules.consent`), `development/parallel-rounds.md`, `integrations/llm-calls.md` (`integrations.llm`), `integrations/engine-bridge.md` (`backend.engine_bridge`), `patterns/feed-ingestion.md` (`backend.domain_pipeline`), `patterns/section-registry.md` (`frontend.cms`: sections, UI copy with its owner as a stated choice, links an editor types).
- **Backend, corrected:** query booleans use `zBooleanish`, never `z.coerce.boolean()`, which reads `"false"` as `true`; three docs told generated code to coerce. Integration tests take one database per file once an append-only table exists, because `TRUNCATE` cannot run against the kit's own trigger.
- **Backend, added to existing docs:** `FOR NO KEY UPDATE` on parent rows and refusals that commit before they throw (`database/transactions.md`); exits, action flags, publish preconditions and a status another system owns (`patterns/state-machines.md`); forwarded writes derive the downstream key, low-entropy bodies fingerprint under a pepper, a plaintext answer stores nothing (`standards/idempotency.md`); field values bound to their row (`security/secrets-management.md`); verified copies (`operations/backups.md`); a one-time token bound to its flow (`security/account-flows.md`); global effects need a platform permission (`backend/services.md`); delivery rows say what happened, lead-time cut-offs apply to reminders only (`infrastructure/notifications.md`); writing smoke scripts and demo data (`operations/scripts.md`); HEIC keeps its metadata, erased leads stay out of what asks someone to act, two stated choices (`patterns/public-lead-intake.md`); HTTP/2 on a static panel host (`environments/prod.md`); the deploy order of a new public field (`integrations/site-revalidation.md`); the `ignored-source` fence.
- **.NET:** `NumberStyles.Number` was wrong for inbound decimals, since `"1,5"` parses to `15` (`core/standards/serialization.md`). A simulated feed is labelled end to end (`domain/execution-adapters.md`). New `domain/strategy-evaluator.md`.
- **Generator:** known deviations carry a severity and one owner row, and the High rows reach the user unprompted. A polyglot repo has one root `ai-context/contracts.md` (ORCHESTRATOR §Fullstack, META_RULES §8, MAINTENANCE §Monorepo). New keys: `backend.external_clients`, `backend.engine_bridge`, `modules.consent`, `integrations.llm`, `frontend.design_export`, `product.priced_catalogue`. `SYNC.md` gains the `dotnet` and `mobile` tags, and reads a project adapted from a sibling as a delta.
- **Frontend core:** `:focus-visible` can match a clicked link after a key press, and a modality flag answers the complaint (`accessibility`, which also keeps the opener in a ref because Safari does not focus a pressed button). One `useBlocker` per screen (`versioned-writes`). Polling stops when the tab is hidden or idle (`data-fetching`). Every `no-data` says what lands there (`empty-states`). A Turkish suffix on a number is computed (`i18n`). A timing without its machine load is not evidence (`browser-proof`).
- **Frontend admin:** a drawer's form session is per open (`drawer-lifecycle`); a scrolling `<main>` is a containing block, and the boot overlaps instead of queueing (`admin-shell`); one Create for a record with child collections (`crud-surfaces`); publish rules before the press, what a section card shows, per-device editing (`content-editor`); `IN_USE` counts (`media-library`); query keys in the link contract (`contract-tests`); no internal words on screen (`records-and-language`); a list that fits on one page shows only its count (`data-table-standard`).
- **Frontend ui, new:** `design-source-map` (`frontend.design_export`), `site-audit-sweep`.
- **Frontend ui, corrected:** a 429 is not a missing page: the kit's read snippet would have served and cached a real 404 (`public-rendering`). A full-bleed hero is not the LCP, and a resting scale of 0.99999 was counted in 0 of 5 runs: the first visit's LCP is text (`marketing-widgets`).
- **Frontend ui, added:** the data cache outlives a rebuild, a site built before its API proves the swap, a filterable index as a named exception, first-load levers and a memory budget, the LCP photograph in a client component (`public-rendering`); route curtain, smooth scroll re-measures before a jump (`reveal-and-motion`); the consent banner gives room (`analytics-and-consent`); the action under the last picker (`conversion-and-onboarding`, `app-shell-ui`); big type, short laptops (`marketing-and-landing`); count-ups keep their box (`marketing-widgets`); text over a photograph is measured from pixels (`images-and-media`); a form on the landing stays out of the first load (`lead-forms`); per-device sections, a palette the client picks, links classified again on render (`cms-driven-pages`).
- **Lane `altek-ui`:** eleven pitfalls read in source at v3.37.0: `Pagination`, `DateRangeField`, `SensitiveFieldReveal`, `EmptyState`, `DefinitionList`, `SelectControl`, `CommandPalette`, `SecretField` and `generateSecret`, `Toaster`, `KanbanBoard` text, `DataTable` under width pressure.
- **Held for a person, not moved:** whether a refused write stores its answer (the backend doc says sub-500 answers are stored, `core/write-safety.md` says refusals store nothing); whether a look may raise the interaction-effect ceilings, and what a motion budget measures; a lighter shell, a touch floor and a word colour beside `@altek/ui`, with the look `warm-atelier`; money as integer minor units on one currency; a visitor's own form draft in `sessionStorage`; an approved export against a kit rule; adapting a sibling instead of generating; legal acronyms in code names; a length row for domain briefs; the backend and mobile realtime defaults. Not shipped, so held: the look `warm-editorial`.
- **Existing repos:** replace every `z.coerce.boolean()` on a query; on .NET replace `NumberStyles.Number` on inbound decimals; a site using the 0.99999 scale re-measures its LCP; a public read's 429 throws; a menu or button link an editor types moves to the whitelist grammar.

## 3.3.0 — 2026-11-04

A full sync: rules six project families wrote by hand moved into the kit, and the kit gained a catalog, so a new project inherits by what it is, not only by which template it uses.

- **Catalog, new (`catalog/`):** eight product families (`erp`, `ops-platform`, `ecommerce`, `health-tourism`, `crm`, `travel-agency`, `recruiting`, `corporate-site`), each a fixed `FAMILY.md` plus domain docs emitted under `domain/`; two lanes (`altek-ui` with its components, shell, pitfalls, easy-to-miss and design-value docs under `standards/kit-*`; `hand-built`); seven measured looks; `catalog.json` and `registry.json`; the read-only contract the platform will read (`PLATFORM_LINK.md`). `crm` and `travel-agency` are `planned`, and say so.
- **Sync, new:** `SYNC.md` (scope tags, porting gate, candidate format) and `tool/harvest.sh`. Generated repos carry `ai-context/context.stamp.json`.
- **Interview:** Q1b family, lane with the Turkish-locale gate, look, Q8b CI; new optional modules. New keys: `product.family`, `frontend.lane`, `frontend.look`, `frontend.time_zone`, `frontend.scope_selector`, `frontend.field_screens`, `frontend.cms`, `frontend.document_editor`, `frontend.boards`, `auth.scoped_roles`, `auth.step_up_levels`, `backend.approvals`, `backend.module_manifest`, `backend.ledgers`, `modules.notifications`, `modules.data_classification`, `modules.secrets_ref`, `integrations.webhooks_outbound`, `integrations.site_revalidation`, `ops.ci`. `modules.realtime` now takes `ws` or `sse`. `not` joins the condition grammar.
- **House defaults:** NestJS 11 on Fastify 5 (`backend.framework=nestjs`), Node 26 LTS, GitLab CI that never deploys. Mode A still documents what it finds.
- **Backend, new:** `examples/core-modules-nestjs/` (the eight core modules on Nest, emitted as `examples/core-modules/`), `operations/ci-cd-gitlab.md`, `security/scoped-role-assignments.md`, `security/step-up.md`, `security/audit-chain.md`, `security/session-variants.md`, `security/data-classification.md`, `database/roles-and-probes.md`, `database/period-close-and-integrity.md`, `development/fence-tests.md`, `standards/status-vocabulary.md`, `patterns/state-machines.md`, `patterns/approval-chain.md`, `patterns/public-lead-intake.md`, `architecture/module-manifest.md`, `architecture/extensibility.md`, `integrations/outbound-client.md`, `integrations/webhooks-outbound.md`, `integrations/payments.md`, `integrations/site-revalidation.md`, `infrastructure/realtime-sse.md`, `infrastructure/notifications.md`, `infrastructure/attachments.md`.
- **Backend, corrected:** a job lock is a short claim plus a lease row, never a session lock held across a job (`withJobLock`, `jobs/scheduler.md`, `database/transactions.md`); rate limits run in two stages (`security/rate-limit.md`); refresh reuse revokes the family, not every session (`security/auth.md`); the attachment and audit-chain sections moved to their own docs. Other docs link the core-module README, because the two sets name three files differently.
- **Frontend core, new:** `state-vocabulary`, `disclosure-and-exit`, `anchored-layers`, `skeleton-frame`, `field-behaviours`, `versioned-writes`, `personal-data-on-screen`, `write-safety`, `css-and-hydration-traps`, `realtime-sse`, `browser-proof`.
- **Frontend admin, new:** `honest-data`, `critical-actions`, `table-behaviours`, `panel-motion`, `chart-behaviours`, `home-composition`, `access-on-screen`, `records-and-language`, `drawer-lifecycle`, `keyboard-and-palette`, `trash-and-restore`, `import-export`, `small-panel`, `approval-inbox`, `scope-selector`, `field-screens`, `content-languages`, `content-editor`, `media-library`, `document-editor`, `boards-queues-calendars`, `step-up-ux`, `contract-tests`, `state-scan`, `scenario-matrix`, `browser-audit-sweep`.
- **Frontend ui, new:** `public-rendering`, `lead-forms`, `reveal-and-motion`, `multilingual`, `cms-driven-pages`, `marketing-widgets`, `images-and-media`, `feedback-in-place`. One style pack: `editorial-soft`.
- **Frontend, corrected:** the z ladder, the loading ladder (nothing with space held under 200 ms), error-message precedence (renderer, server sentence, dictionary, generic), prefetch on intent and never on hover, `pointer: coarse` zoom floor, no `role=button` on a table row, `realtime-websocket` under `modules.realtime=ws` only; motion, skeleton-gallery and style-pack examples skipped when a kit supplies them. Bare `[--token]` brackets in two ui docs, which compiled to nothing, are fixed.
- **Decided while merging, and recorded where they apply:** row actions are 1 to 3 visible text buttons plus a labelled overflow, never kebab-only; KPI lone figures in the body face, mono for columns; a sensitive reveal is "logged and said so", with a reason only for special-category or compliance data; a denied route defaults to not-found; a panel's dates read in one business time zone; realtime is hint-only; undo toast only where nothing cascades and nothing is audited; export up to 5 000 rows as a file, beyond that a job, under its own permission.
- **Root files:** INDEX caps 160 generated and 200 template, with the numbered list read as a catalogue; `history/` for slice records; `tool/selfcheck.sh` covers `catalog/`, with an optional gitignored `tool/private-names.local`; VALIDATION checks the stamp and overlays and no longer calls AGENTS.md byte-identical to a file it differs from by a line.

## 3.2.0 — 2026-10-11

Cumulative additions back-ported from three generated repos (an ERP backend, a health-tourism
backend and admin, and two kit-consuming frontends) — patterns those projects had written by
hand because the kit lacked them.

- **Backend template, new docs:** `MAINTENANCE_NOTES.md` (sync triggers, template docs not
  generated with reason and add-when, planned-but-absent modules, open drift with stable IDs,
  generator version, agent checklist); `architecture/nestjs-mapping.md` (`backend.framework=nestjs`:
  kit concept → NestJS idiom table, the Fastify/guard/interceptor execution order, fail-closed
  guards, module rules, per-doc deltas the generator applies); `standards/list-query-contract.md`
  (`zListQuery`: `q` per-word search, `sortBy` allow-list as a security boundary, scope inside
  `WHERE` with 404 for out-of-scope ids, cursor lists for ledgers, bulk per-id results capped at
  500 with no `all: true`, optimistic `version`); `patterns/resource-pattern.md`
  (`backend.generic_crud`: resource definitions as data, generic CRUD service and controller
  factory, generated routes, guarantees); `security/session-and-device-tracking.md`
  (`auth.enabled`: client signal collected once, `user_devices`, session columns, security
  events, detections, local GeoIP, consent-bound precise location, retention, the user's own
  session list); `security/internal-controls.md` (`auth.admin_surface`: separation of duties,
  four-eyes thresholds, reason codes, anomaly reports, access reviews); `infrastructure/email.md`
  (`modules.email`: one transporter, outbox-only sending, catalog, templates, delivery semantics);
  `infrastructure/push.md` (new key `modules.push`: content-free payload, four recipient filters,
  endpoint allow-list against SSRF, provider outcomes, browser rules); `operations/backups.md`
  (dump job + script, off-host copy, freshness alerts, restore rehearsal);
  `operations/security-operations.md` (perimeter, rotation calendar, vulnerability SLAs,
  paging signals, incident response, hardening checklist).
- **Backend template, extended docs:** `database/migrations.md` gains "Database objects the ORM
  cannot model" (invariants file re-applied after every migration, behaviour checks, hand-written
  SQL instead of `migrate dev` once triggers or partial indexes exist, test-database drift);
  `security/audit-and-reauth.md` gains the tamper-evident hash/HMAC chain, append-only trigger,
  nightly verify with an owner, DENIED/FAILED results, the two write paths;
  `infrastructure/file-storage.md` gains attachments (generic link vs explicit FK, reference
  registry, classification); `security/rbac.md` drops the `SUPER_ADMIN` code-level bypass — the
  role holds every key by seed, no guard short-circuits on a role name, break-glass is a
  time-boxed audited grant; `architecture/architecture-styles.md` states the module-boundary
  lint in the `no-restricted-imports` `regex` form — a `group` pattern starting with `#` is read as
  a gitignore comment and silently matches nothing — with a negative test.
- **Frontend template, new docs:** `MAINTENANCE_NOTES.md`; `standards/ui-kit-consumption.md`
  (new key `frontend.ui_kit`, tokens `{{UI_KIT_PACKAGE}}` / `{{UI_KIT_VERSION}}`: pinned tag, the
  four mandatory consumer steps of a source-shipping kit, cascade order and seed-derived brand
  members, no CSS overrides, the generated `reference/ui-kit-surface.md`, upgrade ritual,
  structural shell contracts); `development/preview-bench.md` (admin profile: iframe width
  switch, URL-carried state, mock server answering 501 for unknown routes, anonymous relative-time
  fixtures, production-mode CSP check); `standards/resource-screens.md` (new key
  `frontend.generic_resources`: one list page and one editor driven by `ResourceConfig`
  mirroring the backend definition, dependent-field keys, field kinds, draft ↔ body, mirroring
  rules). `core/component-system.md` and `core/dev-workflow.md` carry the kit-surface and
  preview-bench rules; backend `development/ai-rules.md` and `feature-checklist.md` carry the
  list-contract and maintenance-notes rules.
- **Root files:** DISCOVERY adds `backend.framework`, `backend.generic_crud`, `modules.push`,
  `frontend.ui_kit`, `frontend.generic_resources`; ORCHESTRATOR Q2 offers the NestJS framework
  and the external-kit question, Q7 adds push and generic CRUD, the backend and frontend
  assemblies gain the nestjs-mapping and kit-wins steps, the working sequence writes
  MAINTENANCE_NOTES with INDEX and PROJECT_MAP; the Node baseline moves to 24 LTS (Node 22 is in
  maintenance; Node 26 enters Active LTS on 2026-10-28); META_RULES §5 and VALIDATION name the
  maintenance notes.
- **Second back-port pass** (same repos; the writers' changes plus their registration):
  - *Backend, events and tenancy:* `architecture/domain-events-and-outbox.md` — `availableAt` backoff
    (30 s × 2^(n−1), 6 h cap; `DEAD_LETTER` after 10 attempts or on `PermanentDeliveryError`),
    per-aggregate ordering guaranteed until dead-letter, admin outbox list/retry
    (`auth.admin_surface`), a Health section (relay-lag gauge `outbox_oldest_pending_age_seconds`,
    route-map wiring typecheck), `tenantId` on `OutboxEvent`, money in event payloads as a decimal
    string, and a TTL-bounded `authz:invalidate` exception row; `jobs/background-jobs.md` runs
    `outbox.relay` on the six-field 3 s cron. `architecture/multi-tenancy.md` — scoping fails closed
    (`TENANT_CONTEXT_MISSING`), the raw-db exception for system jobs is removed, §Work outside a
    request covers `acrossAllTenants`, `forEachTenant` and `systemContext(source, runId, { tenantId })`
    with the lock outside the loop, and the leak test covers jobs and consumers; the singleton
    client no longer stacks a tenant extension (`database/data-access.md`, the db example).
  - *Backend, standards:* error-handling — production `details` policy (5xx never; 4xx only for
    `DETAILS_EXPOSED_IN_PROD` codes, reviewed as data exposure), the translation table, existence-hiding
    flows catch their own unique violation, catalog rows `INVALID_STATE_TRANSITION`
    (`Errors.invalidTransition`), the tenancy codes and `NOT_RUNTIME_MUTABLE`; validation — absent ≠
    empty with `forUpdate` and the `check:update-defaults` gate, `flattenIssues` as the only ZodError →
    `details` converter, boot-time Zod messages (never a per-parse map; `standards/i18n-api.md` follows),
    U+0000 stripped before the parse, `zDateOnly`/`zDecimal`/`zMoney` (the doc is at its 200-line cap —
    the next rule needs a split); api-standards — §Wire formats (instants ISO 8601 UTC, business dates
    `YYYY-MM-DD`, BigInt as a string, and money as a decimal string at the column's scale + ISO 4217
    `currency` instead of integer minor units; HARD RULE: money is never a JS `number`); openapi — the
    per-route minimum (`operationId`, named response DTO, `default` → `ErrorResponse`) and route/response
    coverage gates; configuration-and-env — the runtime config registry entry contract (Zod `schema` on
    write and read, `defaultValue` pinned by a registry test, `{ value, version }` writes, 422
    `NOT_RUNTIME_MUTABLE`, `CONFIG_ROW_INVALID` fallback, secrets only as is-set booleans, 5-minute
    re-sync behind fire-and-forget pub/sub, Rule 5) and `APP_TIMEZONE` / `FORCE_EXIT_MS` / `HEALTH_PORT` /
    `GIT_SHA` in `envSchema`.
  - *Backend, layers and security:* services — fetch → reach → state → act, `assertTransition` over
    `<domain>.transitions.ts`, `systemContext(source, runId)` for headless callers (`actor: "system"`
    on `RequestContext`); transactions — when to open `withTx` (never for a list page's `count` +
    `findMany`), SMTP / object storage / Redis-queue enqueue kept out (pg-boss tx-enqueue excepted), `db`
    inside `fn` escapes the transaction, optimistic-lock `version` default 1, anti-patterns; middlewares —
    `X-Request-Id` adopted only when it matches `^[A-Za-z0-9._-]{8,64}$`, jobs mint their own; csrf — the
    no-session pass, a verified cookie without `sid` → 403, the `csrfProtect` check order, exact-path
    login/refresh exemptions, six test-matrix rows; rbac — the `authz:invalidate` bus behind the
    permission cache, `assertOwnership` with an optional read reach (404 outside it, 403 inside),
    outbox permission keys; http-security — complete CORS `allowedHeaders`/`exposedHeaders`, rich-text
    allow-list on write, `csvCell` exports, SVG kept out of the image policy; audit-and-reauth — the
    `withAudit` row contract (**breaking:** `includeBody` → the `bodyFields` allow-list, new
    `actorType`/`result` columns, `skipAudit` suppresses only the SUCCESS row), `SensitiveAccessLog` +
    `recordSensitiveRead`; file-storage — `incoming/` → quarantine → permanent with server-side
    verification, bucket lifecycle rules, file reach (`assertLinkableFile`).
  - *Backend, runtime:* scheduler — an explicit IANA `timezone` per job (default `APP_TIMEZONE`), the
    business-day helper, `runFn` receives `runId`; logger — `path` without the query string (never
    `req.originalUrl`/`req.query`/body), `HTTP_4XX` level per error-handling, `service`/`version`/
    `environment` on every line, jobs pass `systemContext`, the two `console` exceptions, `LOG_HTTP_BODY`
    removed; observability — the outbox lag gauge and its alert (> 600 s); health-and-shutdown —
    non-HTTP roles probe on `HEALTH_PORT`, `env.FORCE_EXIT_MS` with a per-role grace table (HARD RULE:
    explicit grace > `FORCE_EXIT_MS`), migration readiness `ok`/`pending`/`ahead`; nestjs-mapping —
    decorator-metadata runners (SWC, never `tsx`; Vitest setup by Vite version; value-import HARD RULE),
    the root-module provider-registration HARD RULE, the shutdown mapping (`app.close()` hook order, no
    `enableShutdownHooks`). Docker, process-roles, prod, backups, ci-cd and the core-module examples
    follow (`HEALTHCHECK` on `HEALTH_PORT`, `stop_grace_period` per role, `openapi:gen`).
  - *Frontend:* widget-catalog + i18n — a calendar date is a `YYYY-MM-DD` string (new i18n §Dates,
    `todayIso()`); design-tokens — z-index ladder `--z-sticky 10 < --z-shell 20 < --z-overlay 50 <
    --z-modal 60 < --z-dropdown 65 < --z-toast 70` (portalled menus above modals, the shell over sticky
    table stacks), theme-before-paint in `public/theme-init.js` (`theme.dark`) with a HARD RULE against
    inline `<script>` enforced by `tests/csp-policy.test.ts`; design-style instantiation writes a
    `## Measured contrast` table (`_catalog.md` step 7, VALIDATION item 9; thresholds stated once in
    accessibility); api-client — header set aligned with the backend (`x-request-id` replaces
    `x-trace-id`, `content-type` only with a JSON body, `x-app-platform: WEB` in cookie mode, the `csrf`
    cookie re-read for the replay), the caller's `AbortError` passes through, `ApiError.requestId`,
    presigned direct upload (`putToStorage` + `waitUntilReady`, `modules.uploads`), no retry in
    `request()`; types-dtos — `Envelope<T>` and `Page<T>`/`CursorPage<T>` replace `ApiResult`/`Paginated`
    (data-fetching, testing and the admin examples migrated); data-fetching — Query is the only read-retry
    owner, `keepPreviousPage(params)`, a disabled query is not a loading one; errors-and-monitoring —
    boundary placement (shell, pathless screen child, public routes), the code → message map with its
    completeness test, a 5xx-only support code, the chunk-reload guard; performance-budgets — initial JS =
    entry + modulepreload list read from the Vite manifest, per-lazy-chunk gzip budgets, `MAINTENANCE_NOTES`
    "Accepted, not drift"; forms — fields with the user's own details REQUIRE semantic `autoComplete`
    tokens (WCAG 2.2 SC 1.3.5); component-system — `Button loading` is a focusable `aria-disabled` lock;
    conversion-and-onboarding — new key `frontend.lead_capture` with §Lead capture and contact paths
    (`lead_submitted` / `contact_clicked`); the landing example follows its normative docs
    (`.scroll-reveal` with the motion-system opacity floor, `track()` events, restated HARD RULEs linked).
  - *Registration:* DISCOVERY adds `frontend.lead_capture` (and the per-service grace to the process
    scan); ORCHESTRATOR Q5 asks it for `frontend-ui`; INDEX glosses refreshed, a lead-capture routing
    row, services and multi-tenancy on the job/channel row, the frontend Perf summary counts entry +
    modulepreload; the new rules land in backend `development/ai-rules.md` (§1 building blocks, §3 HARD
    RULEs and per-feature checks, §4 sync lines) and `development/feature-checklist.md`, and in the
    frontend `development/dev-workflow.md` (AI rules 6–9; Data & API client, Errors and Lead capture
    gate groups); META_RULES §2 holds the instantiated design-language doc to the 200 cap.
- Existing repos: add `MAINTENANCE_NOTES.md` and the docs whose condition is true; apply the
  `security/rbac.md` bypass removal and the migrations section where the project has raw SQL objects.
  From the second pass: the audit `bodyFields` allow-list and the money wire format are breaking —
  migrate the AuditLog writer and every money field together with their clients; add `APP_TIMEZONE`
  to every environment; frontends rename `ApiResult`/`Paginated` to `Envelope`/`Page` and re-enable
  autofill on own-details fields. Repos with localized folder, route or identifier names rename
  them to English and keep their public URLs through the route map.
- **English names in code (all templates):** META_RULES §1 makes every name a doc prescribes —
  files, folders, routes, API paths, fields, query params, DB names and enum values, keys,
  identifiers — English ASCII whatever the product locale; only user-facing copy and content is
  localized. Frontend `routing-and-navigation.md` gains §Localized public URLs (one
  `src/lib/routes.ts` map: typed path builders, Next rewrites plus permanent redirects, localized
  query params only inside the URL-state codec); the naming sections of frontend
  `project-structure.md` and `dev-workflow.md`, backend `coding-style.md` and `ai-rules.md`, and
  the mobile, dotnet, lowlevel and unity style docs state it; ORCHESTRATOR Q6 asks the public-URL
  language, DISCOVERY flags localized folder names as a Known deviation, VALIDATION adds check 13.
- **Interaction effects off by default (frontend):** `performance-budgets.md` gains §Interaction
  effects — custom cursors, pointer followers, magnetic/tilt elements, smooth-scroll libraries and
  scroll interception, preloaders, page curtains and fixed blend/filter layers exist only when the
  user confirms them (a brief naming one is a question, not a decision); a confirmed effect keeps
  flow (CSS `cursor: url()` instead of a JS-drawn cursor, 1:1 pointer tracking, light wheel-only
  smooth scroll, preloader ≤ 1 s once per session, curtain ≤ 400 ms, off on touch and reduced
  motion). `marketing-and-landing.md`, the `design-craft.md` checklist (item 11) and ORCHESTRATOR Q3
  point to it.

## 3.1.1 — 2026-10-07

- **`tool/selfcheck.sh`** — the VALIDATION kit self-checks as one script for every template
  (tokens ↔ PLACEHOLDERS, condition keys ↔ DISCOVERY, MANIFEST ↔ INDEX both directions incl.
  glob and placeholder rows, link targets against generated paths, length caps, IF balance,
  language and private-name scans, duplicated HARD RULEs); exit 1 on failure; `.gitlab-ci.yml`
  runs it on every push. VALIDATION §Kit self-checks, MAINTENANCE and README point to it.
- `templates/frontend/design-styles/_catalog.md`: the kit links to ORCHESTRATOR/VALIDATION were
  one directory short (`../../` from `design-styles/`); fixed.
- Existing repos: tooling only; no generated doc changes.

## 3.1.0 — 2026-10-06

- **New template `templates/mobile/`** (Flutter 3.47 / Dart 3.13, iOS + Android): `core/`
  (architecture per the official Flutter architecture guide — MVVM, repositories, optional use
  cases, feature-first tree and naming; app startup with the navigation-ready / pending deep-link
  contract; state management as an interview choice — Riverpod 3 default, flutter_bloc 9 variant —
  with request-id guards, emit-after-close and optimistic-update rules; DI; go_router 18 typed
  routes, shell routes, `onEnter` guards, deep links and push routing; one `ApiClient` with the
  interceptor chain, single-flight refresh and `Failure`/`Result` error typing; freezed DTOs and
  defensive parsing; repositories, stale-while-revalidate caching and cursor pagination; storage
  tiers, Drift and offline modes; session/auth; realtime; `ThemeData` tokens with `AppTokens` +
  `AppStyle` slot set; design craft; `App*` widget catalog; screen anatomy; loading/empty/error
  states; forms; motion and haptics; responsive/adaptive; accessibility gates; gen-l10n;
  images/assets; feedback; performance budgets with a CI frame gate; OWASP MASVS v2.1 security
  and privacy; logging and crash reporting; coding style and lints; platform integration, push,
  analytics/consent, background/lifecycle; flavors, CI/CD and release, store compliance, native
  config; agent rules, feature checklist, dev workflow, pitfalls; testing) + `profiles/consumer/`
  (onboarding, growth, monetization, store presence, consumer UX) / `profiles/enterprise/` (SSO,
  managed config/MDM, offline-first sync, data capture, role-based UI, kiosk, enterprise UX) +
  12 design-style packs filling the `AppStyle` slot set + examples (feature, bootstrap and
  router, API client, theme, list screen, form screen, testing recipes, style-pack swap, deep-link
  routing, onboarding flow, offline sync queue). Research-backed; version facts dated.
- **Root files:** ORCHESTRATOR Q1 gains `mobile-consumer` / `mobile-enterprise`, a §Mobile
  interview (M0–M9), a §Mobile assembly section and the CLAUDE.md digest line; DISCOVERY
  `mobile.*` keys, `auth.biometric` / `auth.sso`, and a Flutter scan checklist; PLACEHOLDERS
  mobile tokens; VALIDATION check 9 and the IF-key self-check cover mobile; MAINTENANCE mobile
  triggers; README template row.
- Existing repos: no generated doc changes shape.

## 3.0.1 — 2026-09-29

- dotnet `core/build/containers-and-deployment.md`: the systemd unit example put `# …` notes after
  values; systemd has no trailing comments, so a note became part of the value (`TimeoutStopSec=30  # …`
  does not parse). Notes now sit on their own lines and the rule is stated.
- dotnet `core/build/ci-pipeline.md`: `TreatWarningsAsErrors` also turns NuGet (NU) warnings into errors
  (it is not compiler-only); `-warnaserror` adds the remaining MSBuild task warnings (MSB*).
- Existing repos: re-read the two generated build docs; nothing changes shape.

## 3.0.0 — 2026-09-28

Breaking: the `unity-game` template is now English (was Turkish and frozen) and has a
`MANIFEST.md` with conditional rows; two new templates; interview Q1 gains four project types.

- **New template `templates/lowlevel/`** (C / C++, Rust variant): `core/` (language pins,
  safety-standards map, error values, UB/integer and buffer rules, memory/ownership, lock-free
  concurrency, cache layout, time/clocks, modular C and C++, functional style, API/ABI, style,
  CMake, dependencies, hardening and optimization flags, static analysis, sanitizers + fuzzing,
  testing, benchmarking, CI, supply chain, memory-safety roadmap, agent rules, examples) +
  `profiles/embedded/` (firmware layering, execution model, RTOS/ISR, memory/stack, timing
  budgets, watchdog/faults, power, storage, bootloader/OTA, fleet management, protocols,
  logging/tracing, platform SDKs, IoT security standards, secure boot, identity/crypto, threat
  model, vulnerability response, HIL testing, examples) + `profiles/trading/` (sequencer
  architecture, thread/core layout, order lifecycle, pre-trade risk, market data,
  protocols/sessions, fixed-point numerics + clock domains, hot-path discipline, latency budget,
  low-latency logging, simulation/replay, regulatory map, trading operations, Linux CPU/memory/
  network tuning, examples). Research-backed (sources in every doc).
- **New template `templates/dotnet/`** (C# / .NET 10 LTS, C# 14): `core/` (architecture +
  solution-style catalog, platform baseline, coding style, analyzers, async discipline, error
  handling, DI, options, hosting, logging, observability, resilience, serialization, gRPC,
  supply chain, build props, NuGet policy, CI, release, containers, testing, integration
  testing, benchmarking, agent rules, examples) + `profiles/engine/` (engine pipeline, hot path,
  memory/allocation, GC/runtime config, channels, async hot path, time and money, latency
  measurement, state machines, SIMD; optional trading domain: order lifecycle, pre-trade risk,
  execution adapters) + `profiles/service/` (request pipeline, endpoints/validation, OpenAPI,
  traffic controls, auth, EF Core/Dapper, transactions/outbox, messaging/jobs, examples).
- **`templates/unity-game/` reworked** for Unity 6.3 LTS (2026): English, `MANIFEST.md`,
  `{{ROOT_NAMESPACE}}` placeholder, the composition root in its own top assembly
  `{{ROOT_NAMESPACE}}.App` (referenced by no runtime assembly), new docs (dependency injection,
  scene flow, ECS decision, assemblies, async, rendering URP fast path, memory/pooling, prefab
  conventions, Addressables, accessibility, project settings, version control, build size,
  netcode selection, NGO rules, UGS services, dedicated server/anti-cheat, Steam/mobile/console
  platform docs, CI, crash/telemetry/privacy, live-ops, versioning, UI Toolkit MVVM and netcode
  adapter examples); existing rules kept and updated (UI Toolkit vs uGUI decision, Awaitable vs
  UniTask, FishNet 4, UTF 1.9). `development/coding-style.md` removed (duplicate of
  `standards/csharp-style.md`).
- **Frontend admin profile — simplicity set:** `standards/page-types.md` (one page type per
  screen with fixed anatomy and thresholds), `standards/page-anatomy.md` (header with ONE
  primary action, section cards, ≤ 6 sections, save contract, danger zone last),
  `standards/hub-pages.md` (overview page per work area), `standards/role-simplification.md`
  (hide / read-only / disabled, no empty pages, landing per role),
  `standards/simplicity-checklist.md` (cognitive-load gates + PR checklist); examples
  `admin-hub-page.md`, `admin-settings-hub.md`, `admin-record-page.md`; `PageHeader`,
  `SectionCard`, `AttentionQueue` catalog rows; nav entry lands on the hub; PR gate rows.
- **Root files:** ORCHESTRATOR interviews for low-level (L0–L9), .NET (N0–N7) and Unity
  (U0–U7) + assembly sections + Unity discovery mapping; DISCOVERY `lowlevel.*`, `dotnet.*`,
  `unity.*` keys and scan checklists; PLACEHOLDERS token sections; META_RULES: English for
  every template, profile overlays never restate core rules, versioned facts; VALIDATION kit
  self-checks (English-only grep, MANIFEST ↔ INDEX, IF-key vocabulary); MAINTENANCE triggers.
- **Backend and frontend templates made condition-safe:** every internal link in
  `templates/backend/` is now written relative to the generated `ai-context/` root (the v3 link
  rewrite rule; the v2 file-relative links broke once rewritten), links to docs that MANIFEST
  emits only under a condition sit inside the matching `IF` block, and the three inline
  `IF` markers in the backend `PROJECT_MAP.md` tree became closed blocks. VALIDATION's
  "every link resolves" check now holds for any condition set.
- ORCHESTRATOR emission matrix: monorepo `.cursor/rules` files are per package with
  `globs: <package>/**` and `alwaysApply: false` (Cursor ignores `globs` when `alwaysApply`
  is true) plus one workspace router file with `alwaysApply: true`.
- Mode A now records code that violates the project's own rules under a **Known deviations**
  section instead of silently dropping the rule.
- Existing repos: no generated doc changes shape; frontend admin repos add the five simplicity
  docs via the MANIFEST rows (MAINTENANCE.md upgrade path).

## 2.3.0 — 2026-09-25

- Backend `standards/validation.md`: **absent is not empty** — in an update body an absent key
  parses to `undefined`; an optional-text rule maps only `""` → `null`. Zod 4 runs a field's
  transform for an absent key, so `undefined → null` erased a column on every partial update in
  a generated project. Hand-written update schemas get a one-field parse test.
- Frontend `standards/forms-and-validation.md`: dependent fields are hidden while they do not
  apply (not validated, value kept; emptied when their meaning changes); fixed vocabularies are
  pick lists with human labels, never free text with keys in the help; lookup keys read-only.
- Admin `standards/crud-surfaces.md`: long edit pages get an "On this page" outline (side-column
  list with scroll-spy and error counts; a sticky native select on narrower screens), shown
  when the form is taller than 1.5 screens with 3+ sections.
- Existing repos: re-read the three docs; nothing changes shape.

## 2.2.0 — 2026-09-25

- New admin-profile standard **`standards/navigation-ia.md`** (from `profiles/admin/navigation-ia.md`):
  two navigation levels (sidebar entry → sections inside the page), 8–10 entries with a
  ceiling of 12, tabs for 2–5 sections vs a grouped section menu (native select below 52rem of
  content), list/board as a view toggle, child screens with a back link, ONE Settings hub,
  peek drawer before the full record, responsive table for 1024 / 768–1023 / <768. Built from
  NN/g, Shopify, Carbon, GitLab Pajamas, Fluent, Apple HIG, GOV.UK and WAI-ARIA guidance.
- `admin-shell.md`: nav config items carry `screens` (+ `layout`); the smart-sticky contract
  (`useSmartSticky`) is the rule for any column that can outgrow the viewport.
- `dev-workflow.md`: navigation checks in the PR gate (admin profile).
- Existing repos: add the doc via the MANIFEST row (MAINTENANCE.md upgrade path); nothing else
  changes shape.

## 2.1.0 — 2026-09-13

- Kit renamed `setup-ai-context` → **`altek-context`**, and moved to its own repository
  (`gitlab.com/yigittekelioglu/altek-context`) instead of being copied folder-by-folder.
- The generated `ai-context/INDEX.md` footer now reads
  `Generated with altek-context v{{KIT_VERSION}}`. Repos generated before this entry keep
  their original `setup-ai-context v2.0.0` stamp — the footer records which kit built them,
  so those stamps are history and are not rewritten.
- Content of the templates is unchanged; this release is the rename only.

## 2.0.0 — 2026-08-16

Complete overhaul ("Enterprise Context Kit"):

- Orchestration layer rewritten in English, agent-neutral (Claude Code / Cursor / any):
  `ORCHESTRATOR.md`, `DISCOVERY.md`, `META_RULES.md`, `PLACEHOLDERS.md`, `VALIDATION.md`,
  `MAINTENANCE.md` replace the former Cursor-specific root set.
- Greenfield interview flow: project type, stack defaults, design-style selection,
  architecture-style selection, auth transport, optional modules.
- Frontend template restructured into `core/` + `profiles/admin` + `profiles/ui` +
  `design-styles/` (15 selectable visual languages) + reference `examples/`.
- Backend template upgraded to TypeScript strict: Express 5, Zod v4, `req.validated`,
  dual-transport auth (web cookies + CSRF, mobile bearer) as the primary model, plus
  OpenAPI, idempotency, testing, Docker/CI, observability, outbox, and OWASP-depth docs.
- `MANIFEST.md` per template as the single source of conditional-doc mapping.
- Unity template unchanged (routing only).

## 1.0.0 — 2025

Initial kit: Cursor orchestrator + backend/frontend/unity templates.
