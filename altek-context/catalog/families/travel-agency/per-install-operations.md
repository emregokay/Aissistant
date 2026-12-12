# Per-install operations

> Template note (delete on generation): emitted when the product is sold as one install per customer instead of a
> shared multi-tenant service. Applies to any family sold this way.

One customer, one install: separate code deployment, separate database. Isolation is free, a tenant leak is impossible,
and "your data is shared with nobody" is true and sellable. The price is that every update goes out N times.

## What must exist before the third customer

Two or three installs can be done by hand. From four or five, unmanaged updates eat the monthly fee.

| Item | Rule |
|---|---|
| One-command deploy | One script per release, tagged version, same for every install |
| Automatic migrations | Run on every install at deploy, with a failure that stops that install and reports it |
| Per-install config file | Brand, locales, enabled modules, integrations. Code never branches on a customer name |
| Shared monitoring | One view: which install is on which version, which is failing |
| Module switches | A module is on or off by config; off means its routes, menu and jobs are gone |

HARD RULE: no customer name appears in code. A difference between installs is config or a module; an `if (customer === …)` is a defect.

## Contract facts that shape the software

- The software stays ours; the customer gets a right of use.
- Data belongs to the customer: there is a tested export in a standard format, because the exit is a contract line.
- Customer-specific development is priced apart; it may stay exclusive or return to the product. Decide per item.
- Third-party variable costs (payment commission, messaging, voice minutes, LLM, schedule APIs) are the customer's and are visible
  in their panel. Servers, SSL, backups and maintenance are ours.

## Build-time checks

- A config schema validated at boot: an install with a broken config refuses to start and says why.
- Fixtures anonymous and shared; no customer's data in the repo.
- A release note states migrations and config additions, so an install is not surprised.

## Anti-patterns

- A fork per customer.
- A feature flag named after a customer.
- An export "we can write when asked".
- Learning an install is two versions behind from its users.
