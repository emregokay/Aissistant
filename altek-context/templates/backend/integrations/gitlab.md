# Source control reads (GitLab API v4)

> Template note (delete on generation): emitted when `integrations.gitlab` is true. No project has shipped this client yet: the API facts were checked against GitLab's docs and source on 2026-11-04, and the client rules are a design written for the first one. `operations/ci-cd.md` owns the pipeline itself.

This backend reads GitLab to prove which build a release ships. It never triggers a pipeline, never pushes and never deploys: CI builds and tests, and a host pulls the commit itself ([operations/ci-cd.md](operations/ci-cd.md)).

HARD RULE: the client's verb set is `{GET}`, and a fence test asserts it. A write to GitLab is a person's action in GitLab, never a line of this code.

## Auth & config keys

| Key | Layer | Note |
|---|---|---|
| `GITLAB_TOKEN_REF` | `.env`, the role that calls GitLab | names the token: a credential reference or a `0400` key file ([security/data-classification.md](security/data-classification.md)); resolved inside the client, never logged |
| `integrations.gitlab.enabled` | runtime config | kill switch, default `true`; a change is audited |
| project id | the row that owns the repository | the numeric GitLab id, stored, never parsed from a URL |

The token:

- A project or group access token, never a person's token.
- Role `Reporter` reads pipelines and jobs.
- Scope `read_api` limits it to reads, whatever its role.

HARD RULE: a token holding any scope but `read_api` is refused at registration.

Read the scopes from `GET /personal_access_tokens/self` (`scopes`). That route is documented for personal tokens and unverified for a project token: where it refuses, the person registering states the scope and the reference records who said so.

## Client location

`src/infra/gitlab/gitlab.client.ts` (`#infra/gitlab`), on the [outbound client](integrations/outbound-client.md). Base URL `https://gitlab.com/api/v4` or the instance's own; header `PRIVATE-TOKEN`.

| Method | Endpoint | Returns |
|---|---|---|
| `findPipelineBySha(projectId, sha)` | `/projects/:id/pipelines?sha=<sha>&order_by=id&sort=desc` | the newest pipeline of that commit, or `null` |
| `getPipeline(projectId, pipelineId)` | `/projects/:id/pipelines/:pipeline_id` | status, ref, sha, timestamps, web URL |
| `listPipelineJobs(projectId, pipelineId)` | `/projects/:id/pipelines/:pipeline_id/jobs` | job name, stage, status, duration |
<!-- IF:modules.ops -->
| `listDeployKeys(projectId)` | `/projects/:id/deploy_keys` | `title`, `fingerprint_sha256`, `can_push` |
<!-- /IF -->

`sha` is validated with `^[0-9a-f]{40}$` before any call: a short or branch-like value is a `VALIDATION_ERROR`, not a lookup. Every answer is cached for 60 s through the cache facade, namespace `integrations:gitlab` (parts: project id, op, argument).
<!-- IF:backend.multi_process -->

Only the role that runs jobs calls GitLab. The role that serves HTTP reads the cache: a miss answers `unknown` with `measuredAt: null`, and the next call in the jobs role fills it.
<!-- /IF -->

## The reading: three states, never a boolean

| GitLab pipeline status (checked 2026-11-04) | Reading |
|---|---|
| `success` | `pass`: the build exists |
| `failed`, `canceled` | `fail` |
| `created`, `waiting_for_resource`, `preparing`, `waiting_for_callback`, `pending`, `running`, `canceling`, `manual`, `scheduled`, `skipped` | `unknown`: in progress or not decided |
| any other value | `unknown`, logged once: a status this table does not know is never guessed |
| client outcome `timeout`, `auth_error`, `bad_output`, breaker open | `unknown` with the outcome recorded |

Only `pass` proves a build exists. For `unknown` a screen says "pipeline not verified", never "pipeline failed".

<!-- IF:modules.ops -->
## Deploy keys per host

A cross-check, not a registry column: GitLab says which keys a project holds, the host's own probe reports the fingerprint of its deploy key. Keys are generated on the host and never leave it; this backend holds no SSH key.

| Finding | Reading |
|---|---|
| The host's fingerprint is in the list with `can_push = false` | compliant |
| `can_push = true` | violation |
| One fingerprint on more than one host | violation |
| The host's fingerprint is absent | violation |
| No reading from either side | `unknown`, and the row says which side was not measured |

- Compare `fingerprint_sha256`, which comes without the `SHA256:` prefix `ssh-keygen -lf` prints: strip it. `fingerprint` is MD5, and is never compared.
- One key enabled in several projects of the same host is allowed by GitLab and fine here. The same key on two hosts is the violation.
- This route needs role `Maintainer` (the route sits behind `authorize_admin_project`). Scope `read_api` still keeps that token to reads. A `403` here from a `Reporter` token is this, not an outage: use the lowest role the features in use need.

<!-- /IF -->
## Rate limits & budget

GitLab.com allows 2 000 authenticated requests per minute per user today; per-plan limits are announced and not yet in effect (Free: 5 000 per hour, a burst of 100 per minute; checked 2026-11-04). This client caps itself at 60 per minute across all callers, under both, through the rate-limit service with key `integration.gitlab`.

A `429` carries `Retry-After`: honour it, count one breaker failure and return `timeout`. The 60 s cache means a release in flight costs at most one pipeline read and one job list per minute.

## Sync / background jobs

| Job | Cron | Calls |
|---|---|---|
| on demand, not a job | — | `findPipelineBySha`, `getPipeline`, `listPipelineJobs` when a release record is written or opened; the record refetches while its reading is `unknown` |
<!-- IF:modules.ops -->
| `deploy-keys.check` | hourly | `listDeployKeys`, once per project its hosts pull |
<!-- /IF -->

## Failure modes

| Condition | Effect |
|---|---|
| GitLab unreachable, breaker open | readings `unknown`; nothing retries in a loop; only an explicit "verify now" answers 503 |
| Token revoked or scope reduced (`401`, `403`) | outcome `auth_error`, a security event `INTEGRATION_AUTH_FAILED`, the reference surfaces for rotation |
| A commit with no pipeline | `null`: the record says "no pipeline for this commit" and the reading is `unknown` |
| Kill switch off | every call returns `forbidden`; readings are `unknown` and say why |

## Admin endpoints

`GET {{API_BASE}}{{ADMIN_PREFIX}}/integrations` answers per the status row of [integrations/outbound-client.md](integrations/outbound-client.md). A release record shows its reading with its age.

## Anti-patterns

- `POST /projects/:id/pipeline`, `POST .../jobs/:id/play`, `POST .../trigger/pipeline`: any call but a GET.
- A `.gitlab-ci.yml` deploy stage, or a CI job that `ssh`-es into a host.
- A webhook route for GitLab events: poll instead.
- Treating `running` or `manual` as failure, or `skipped` as success.
- A status mapping with no default row: the next status GitLab adds becomes a crash or a green.
- A token with scope `api` "because the other scope returned 403": that 403 is the role, not the scope.

See also: [integrations/README.md](integrations/README.md) · [integrations/outbound-client.md](integrations/outbound-client.md) · [operations/ci-cd.md](operations/ci-cd.md) · [security/secrets-management.md](security/secrets-management.md)
