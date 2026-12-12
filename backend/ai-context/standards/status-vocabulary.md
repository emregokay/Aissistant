# Status vocabulary

Dashboards that map "no data" to green or to zero uptime hide outages. Anything that reports a state uses one vocabulary, and a state nobody measured says so.

HARD RULE: every status DTO carries `outcome`, `severity` and `measuredAt`, never a colour or a boolean. `healthy`, `up` and `ok: boolean` fail review.

## Values

| Outcome | Means |
|---|---|
| `ok` | Measured, within limits |
| `degraded` | Measured, past a warning |
| `failed` | Measured, past a critical |
| `timeout` | Asked, no answer in time. Never success |
| `unknown` | Not measured, or too old to trust |

## Rules

- `unknown` is never green and never an alarm. It is excluded from "all green" and makes an aggregate unknown.
- A failed measurement stores `value = NULL`, never 0.
- A reading older than two intervals degrades to `unknown`.
- An unmeasured item is never rendered as compliant.
- Declare the enums once and export them to the client.
- Legacy values map through a golden fixture, never an `if`.
- `measuredAt` is the server's clock; a client shows the age.

## Aggregates

An aggregate takes the worst of its children, treating `unknown` as its own state: an estate with one unknown host is not "healthy", and not "failed" either.

## On screen

Severity maps to a neutral tone for `unknown`. A freshness label is on every measured value: "measured 2 min ago". A stale value goes grey, instead of disappearing.

## Anti-patterns

- `uptime: 0` for a host nobody polled.
- A green check when a query returned nothing.
- A boolean health in an API response.

See also: [../logging/observability.md](../logging/observability.md) · [../operations/health-and-shutdown.md](../operations/health-and-shutdown.md)
