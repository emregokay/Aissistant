# MANIFEST — family ops-platform

Overlay rows for `product.family=ops-platform`. Format and rules: [../../README.md](../../README.md) §Family overlay.

| Generated path | Source | Package | Condition |
|---|---|---|---|
| domain/product-family.md | FAMILY.md | any | always |
| domain/measured-state.md | measured-state.md | any | always |
| domain/registry.md | registry.md | backend | modules.ops.registry |
| domain/monitoring-and-outcomes.md | monitoring-and-outcomes.md | backend | modules.ops.monitor |
| domain/external-vantage.md | external-vantage.md | backend | modules.ops.vantage |
| domain/agent-protocol.md | agent-protocol.md | backend | modules.ops.agent |
| domain/scripts-and-command-policy.md | scripts-and-command-policy.md | backend | modules.ops.scripts |
| domain/deployments.md | deployments.md | backend | modules.ops.deploy |
| domain/ssh-reach.md | ssh-reach.md | any | modules.ops.ssh |

Defaults this family suggests at the interview (a suggestion, every one is confirmed):

| Answer | Default |
|---|---|
| Project type | `fullstack`, frontend profile `admin` |
| Backend | `backend.framework=nestjs`, `backend.multi_process`, architecture `modular-monolith` |
| Host agent | Its own repository, project type `agent`: `agent.gateway`, `agent.manifest`, `agent.systemd`, generated last, since every earlier slice must work with no server touched |
| Lane | `altek-ui` |
| Look | `control-room` |
| Keys | `auth.scoped_roles`, `auth.step_up_levels`, `auth.rbac`, `modules.realtime=sse`, `modules.jobs`, `modules.data_classification`, `modules.secrets_ref`, `frontend.time_zone=business`, `frontend.boards`, `frontend.document_editor`, all six `modules.ops.*` parts, `integrations.gitlab`, `integrations.healthchecks`; `integrations.hetzner` when the estate runs there |
