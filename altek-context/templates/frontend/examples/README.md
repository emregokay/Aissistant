# Examples

Reference implementations for this project's profile — the concrete "what done looks
like" the layer docs point at. Each file shows:

- Route and guard wiring
- Hooks and query keys used
- Form schema summary
- Error and success states

Every example ends with a `## Why this reads human-designed` block tying its
choices back to design-craft.md. As a generated project's domain grows, add one
mini-runbook per feature following the same skeleton — one example file per
surface type is the floor, not the ceiling.

Admin profile floor: one example per page type that ships — list
([admin-users-page.md](examples/admin-users-page.md)), dashboard ([admin-dashboard.md](examples/admin-dashboard.md)),
hub ([admin-hub-page.md](examples/admin-hub-page.md)), settings hub ([admin-settings-hub.md](examples/admin-settings-hub.md)),
record ([admin-record-page.md](examples/admin-record-page.md)), wizard ([wizard-flow.md](examples/wizard-flow.md)).
Page types are defined in [standards/page-types.md](standards/page-types.md).
