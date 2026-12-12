# CI/CD

> Template note (delete on generation): emitted as `operations/ci-cd.md` when `ops.ci=gitlab`, in place of the GitHub Actions doc. The hosts of this shape pull their own releases.

GitLab CI on a runner that polls GitLab: nothing listens. The pipeline runs the `npm run verify` chain with every step as its own job and its own exit code, then proves the build.

HARD RULE: CI never deploys. `.gitlab-ci.yml` contains no deploy job, no SSH key and no server address: CI cannot reach a host, a host can only pull from GitLab.

## Local gate: `npm run verify`

`verify` runs the steps in order and stops at the first red one; each is its own npm script with its own exit code: `typecheck` → `lint` → the `check:*` fences → `test` → `test:integration` → the fences that read the migrated, seeded dev database ([development/fence-tests.md](development/fence-tests.md)).

HARD RULE: a change is not done while `npm run verify` is red, and every CI job exists locally under the same name, so a red job is reproducible on a developer's machine.

## Pipeline shape

```yaml
# .gitlab-ci.yml: shape only; the jobs are in the table below
stages: [install, verify, build, tag]
workflow:
  rules:
    - if: $CI_ENABLED != "true"              # no pipeline at all until the owner switches CI on
      when: never
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $CI_PIPELINE_SOURCE == "push"
    - if: $CI_PIPELINE_SOURCE == "web"       # one manual run, CI_ENABLED given as its pipeline variable
default:
  image: node:{{NODE_VERSION}}-bookworm-slim@sha256:<digest>   # same major as .nvmrc, pinned by digest
  interruptible: true
  cache: { key: { files: [package-lock.json] }, paths: [.npm/] }
install:
  stage: install
  script: [npm ci --cache .npm --prefer-offline]
  artifacts: { paths: [node_modules/, src/generated/], expire_in: 1 day }
```

Jobs in `verify` run in parallel, each with `needs: [install]`. **DB** jobs add `services: [postgres]`, apply the roles file, run the migration as the migrate role, then connect as the role the step is written for ([database/roles-and-probes.md](database/roles-and-probes.md)). **Docker** jobs run Testcontainers and need the runner's Docker socket or a `docker:dind` service: the test code is identical to a local run.

| Job | Command | Red when | Needs |
|---|---|---|---|
| `typecheck` | `tsc --noEmit` | any strict-mode error | |
| `lint` | `eslint . --max-warnings 0` | a banned import or string of the lint-ban fence | |
| `env-example` | `npm run check:env-example` | a schema key missing from an example env file, in a file whose role must not hold it, or unknown | |
| `update-defaults` | `npm run check:update-defaults` | an update schema fills a key it was not sent, or cannot be verified ([standards/validation.md](standards/validation.md)) | |
| `gitleaks` | `gitleaks git --redact` (pinned image) | any finding | |
| `audit` | `npm audit --omit=dev --audit-level=high` | any critical or high advisory | |
| `ai-context` | `npm run check:ai-context` | an unresolved token or IF marker, an INDEX row without its file, a broken link, a doc over its line cap | |
| `openapi` | export the spec, `git diff --exit-code` on it | the spec from a **fresh** process differs from the committed file ([standards/openapi.md](standards/openapi.md)) | DB |
| `sql-invariants` | `npm run check:sql-invariants` | a trigger is missing, or a refused statement succeeds as the app role | DB |
| `test` | `npm run test` | a failing test, or coverage under the thresholds ([development/testing.md](development/testing.md)) | |
| `test-integration` | `npm run test:integration` | a failing integration or fence test | Docker |

Add one job per fence the project keeps, under the fence's own name.

HARD RULE: no `verify` job carries `allow_failure: true` or `when: manual`; the default branch is protected (no direct push, no force push); a merge request merges only with every job green.

## Switching CI on

The pipeline may stay off until the variable is set: a stated "off" is honest, a red pipeline nobody reads is not.

1. A package consuming a private git dependency: allow this project in that repository's job token settings, so `npm ci` reads it with `CI_JOB_TOKEN` and CI holds no SSH key.
2. Pin the image digest (`docker buildx imagetools inspect node:{{NODE_VERSION}}-bookworm-slim` gives it).
3. While a shared-runner quota counts: one run per slice, `CI_ENABLED=true` for that run only (Run pipeline, or `git push -o ci.variable="CI_ENABLED=true"`), never a project variable.
4. With a runner of your own: never a host that serves production, no deploy key, no read access to an env file or key file. Then `CI_ENABLED=true` becomes a project variable, so every push runs.
5. Protect the default branch once every push runs.

## Build and tag (default branch only)

- `build`: `npm run build` proves the tree compiles under the production `imports` condition. The artifact is kept for inspection only: no host ever downloads a CI artifact.
- `tag`: a manual job on a green default-branch pipeline creates a protected tag `v<package.json version>` on that commit, through the API with a masked token. This is CI's only write to the repository.
- A deploy script accepts the full 40-hex commit SHA, never a branch, a tag name or a short SHA. The host fetches through its read-only deploy key, builds a release folder itself and runs its gates ([environments/prod.md](environments/prod.md)).

## Node version pin

`.nvmrc`, `package.json` `engines.node`, the CI image major and the host runtime major are the same. The `install` job asserts `node --version` against `.nvmrc`. A later major is one merge request bumping all four, merged only after the full chain is green on it.

## Anti-patterns

- `allow_failure: true` or `when: manual` on a `verify` job; a job skipped "for now".
- A deploy stage, `ssh`, `rsync` or `scp` anywhere in `.gitlab-ci.yml`.
- Hand-editing the spec or a golden fixture to make a diff pass.
- `npm install` in CI; `node:latest` or an unpinned major tag.
- `npm audit || true` or `--audit-level=critical`: high advisories fail too.
- Deploying a branch, a tag name, a short SHA, a dirty tree or a commit whose pipeline was not green.
- Exporting the spec from a long-running dev process instead of a fresh boot.

See also: [operations/docker.md](operations/docker.md) · [operations/health-and-shutdown.md](operations/health-and-shutdown.md) · [operations/scripts.md](operations/scripts.md) · [database/migrations.md](database/migrations.md) · [development/testing.md](development/testing.md) · [environments/prod.md](environments/prod.md)
