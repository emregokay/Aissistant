# Product family: Recruiting

> Template note (delete on generation): instantiated as `domain/product-family.md` per
> `catalog/README.md`. Status **in-build**: one live public and seeker and employer panel; the moderation console is design intent against a fixed API, so its rules are recommended, not proven.

## Identity

A two-sided marketplace with a moderator: job seekers apply, employers post, and a third party moderates both. The same person appears in up to four forms, and the moderator sees more than any party. Privacy between the parties is the core of the product, not an add-on.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| Two parties who must not see each other's full data, with a moderator between | One-sided sales: `crm` |
| A public board plus logged-in work on both sides | Internal HR: `erp` |

The shape applies to other two-sided products: a tutor marketplace, a tender board.

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | The visibility matrix for every person-bearing field? | Server masking per party, written before the first DTO |
| 2 | Who approves what? | Employer accounts behind a gate; posts moderated; edits as requests |
| 3 | Is the employer the tenant? | Resolve it from the token and own the check in one helper, or adopt real tenancy |
| 4 | What feeds identity? | A registry lookup replaces user-typed identity fields |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Public site, seeker and employer panels | Seekers, employers | frontend, `ui` | `hand-built` | Information-dense public routes |
| Moderation console | Moderators | frontend, `admin`, possibly a route group in the same app | `hand-built` | Tables, record tabs |
| API | — | backend | — | — |

## Core model

Seeker profile (a CV subtree saved section by section) · corporate · job post (employer-controlled flags: hide company identity, show salary) · application (unique per post × seeker) · update request (payload + number).

Job post: Pending → Active or Declined; Active → Extended or Expired. Application: Pending → employer decision → Interview → moderator decision, final and immutable. Update request: Pending → Approved or Rejected, one-shot.

## Visibility

| Field class | Candidate | Employer | Moderator | Public |
|---|---|---|---|---|
| Name | Full | Surname masked | Full | None |
| National id | Full | None | Masked in rows; raw on the detail behind a reveal | None |
| Documents | Own | No links | Signed links | None |
| Posting flags | — | Own | Read-only once terminal | As flagged |

The server does the masking; the client never derives a masked form from the full one.

HARD RULE: one masking function per audience, in one owner module. Pick the rule from the surface served and reuse it; never copy a moderator formatter onto an employer route. Two modules each had a `formatJobPost`, and the same post leaked salary through one and not the other.

## Screens

| Family | Screens | Notes |
|---|---|---|
| Public | Home, job board (keyword and filters), job detail with Apply, content pages, sign-in for both sides | Two funnels; consent unticked at the gate |
| Seeker panel | Dashboard, CV sections, applied jobs | Sections saved independently; a completeness ring computed in ONE module |
| Employer panel | Dashboard, company, job posts, applicants per post | "Under review" screen behind the gate |
| Moderation | Dashboard, users with CV tabs, corporates, job posts, update-request queue with diff, applications | List → detail with tabs in the URL; status dialogs |

## UX rules of this family

- **A state-aware Apply:** guest goes to login with a validated `next` and returns to the same job; already applied reads "Applied"; a missing prerequisite names the step and links to it. Never a plain CTA that fails server-side.
- **Redirect after login by role.** An employer once bounced through the seeker panel.
- **A CV is not a modal wizard:** each section is separately addressable and saved independently.
- **Queue, diff, decision** for an employer's edit of a live post.
- **Expiry is surfaced** when nothing expires posts automatically.
- **The most exposed surface says so:** a labelled "Personal data" boundary on unmasked blocks.

## Integrations and compliance

Registry lookup for identity and company · SMS for phone verification · SMTP · 15-minute signed document links, with a re-fetch of the parent to mint a new one. Outbound calls stubbed unless a live flag and production are both set. Sensitive categories (disability, criminal record, documents); national ids masked; erasure anonymises because every FK restricts; scan on upload.

## Build order

1. Visibility matrix, auth, tenancy check.
2. Public board and apply.
3. Seeker CV and employer posts.
4. Moderation console.

## Anti-patterns

- A fourth masking variant.
- An employer route reusing a moderator DTO.
- A signed link in a toast or a log.
- An illegal transition offered as a button.
- Four hand-copied ownership checks.
