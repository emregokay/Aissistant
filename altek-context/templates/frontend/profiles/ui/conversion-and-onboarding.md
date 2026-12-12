# Conversion & Onboarding — UI Profile

Rules for the paths where {{PROJECT_NAME}} wins or loses visitors. Forms follow
[standards/forms-and-validation.md](standards/forms-and-validation.md); every measured
event follows [standards/analytics-and-consent.md](standards/analytics-and-consent.md).

<!-- IF:auth.enabled -->
## Signup

- Social-first order: SSO buttons on top, "or" divider, then the email form. SSO
  buttons use provider-official marks, full width, 44px height.
- Progressive profiling: signup collects email + password ONLY. Name, company, role,
  and preferences are collected during first run or later — never at the gate.
- Password rules are live-validated inline: a checklist under the field flips each rule
  as the user types, driven by the same Zod schema
  (`features/auth/forms/signup.schema.ts`) — never revealed only on submit error.
- "Email already registered" renders as an inline field error with a "Log in instead"
  link — never a toast, never a generic failure.
- Show-password toggle instead of a confirm-password field.

```ts
// features/auth/forms/signup.schema.ts — one schema drives field + checklist
export const passwordRules = [
  { id: "length", test: (v: string) => v.length >= 12, label: "12+ characters" },
  { id: "mix", test: (v: string) => /[a-z]/.test(v) && /[0-9]/.test(v), label: "Letters and numbers" },
] as const;
```

## First-run experience

- Onboarding checklist widget: 3–5 tasks with a progress ring, rendered as a
  dismissable card on the home surface. Tasks auto-complete from real events (query
  data), never manual checkboxes. Completion and dismissal persist per user
  server-side. On 100%: one celebration moment, then the widget removes itself.
- Empty states ARE the onboarding: first-visit surfaces render
  `EmptyState variant="onboarding"` with one primary action that starts the real task
  ([standards/empty-states.md](standards/empty-states.md)) — never a bare "No data".
- `Tour` (see [standards/widget-catalog.md](standards/widget-catalog.md)):

HARD RULE: a Tour has ≤5 steps, is skippable at every step, and never auto-starts more
than once per user.

## Feature announcements

- Pattern: spotlight popover anchored to the new control — dimmed page, highlighted
  target, title + one benefit sentence + optional "Learn more" secondary.
- Shown once per user per feature key (persisted server-side); dismissable via X, Esc,
  and outside click; max ONE announcement per session; never shown simultaneously with
  a Tour or during a form in progress.
- Motion: popover follows the overlay contract in
  [standards/motion-system.md](standards/motion-system.md); the dim layer is
  transform/opacity only.

## Review / NPS prompt etiquette

| Rule | Detail |
|---|---|
| Trigger | Only after a success moment — task completed, value visibly delivered |
| Never | On errors, empty states, during the first session, or while a form has focus |
| Cooldown | 90 days after any ask, answered or dismissed |
| Opt-out | "Don't ask again" is always offered and is permanent |
| Form | One question first (score), details optional after — never a multi-field modal upfront |

HARD RULE: review/NPS prompts never appear on an error screen or during a user's first
session.
<!-- /IF -->

<!-- IF:frontend.lead_capture -->
## Lead capture and contact paths

| Rule | Contract |
|---|---|
| One lead form | One lead-form component; every quote / consultation / "start a project" CTA scrolls to it (`#contact`) or opens the page that renders it — never a per-CTA route, modal, or copy of the form. Non-lead forms (careers, feedback, newsletter) are separate components |
| Placement | The primary CTA repeats only at decision points — header, hero, after proof, page end — never after every section |
| Option pages | A page where the visitor picks options puts its one primary action ≤ 80 px under the last picker, a direct channel as the quiet second. A visitor who chose a size and a finish once had nothing to press: the first contact link was 1 297 px below at 390 and 1 956 px at 1440 |
| Page end | Service, product and case pages end with a conversion block (CTA band or the form) before the footer; legal and index pages rely on the header CTA. 404 and route-error screens add a direct contact link beside "Go home" / "Try again" ([standards/routing-and-navigation.md](standards/routing-and-navigation.md)) |
| Expectation | The expected response time stands next to the submit button ("We reply within 1 business day") |
| Context | A CTA on an entity page (service, product, listing, person) prefills that entity into the form and into `lead_submitted` |
| Success | The form is replaced in place by a success panel — focus moves to its heading; it states what happens next and offers a direct contact link; no toast. A campaign thank-you route is a `noindex` utility page ([standards/seo-meta-and-social.md](standards/seo-meta-and-social.md)) |

- `tel:`, `mailto:` and chat links render through one link component per channel: a real
  `<a href>` in the rendered HTML (never a `button` + `window.open`),
  `track("contact_clicked", { channel, placement })` on click; tracking never prevents or
  delays the browser following the link.

HARD RULE: a lead form never renders in a pop-up or modal — it lives in the page.
<!-- /IF -->

Form contract, anti-spam, phone and channels: [standards/lead-forms.md](standards/lead-forms.md).

## State-aware CTAs

A CTA reflects eligibility: a guest goes to login with a validated `next` and returns to the same item; already done reads "Applied", disabled; a missing prerequisite names the step and links to it. Never a plain CTA that fails server-side. A profile of many sections is not a modal wizard: each section is separately addressable and saved independently, and a completeness figure is computed in ONE module.

## Friction log

HARD RULE: every required field on a conversion-path form (signup, checkout, upgrade,
contact) carries a one-line justification comment in its schema file; a field that
cannot be justified becomes optional or moves to progressive profiling.

```ts
// Each required field justifies itself where it is defined:
email: z.string().email(),        // required: the address we reply to
company: z.string().optional(),   // deferred: asked later, never at the gate
```

A marketing opt-in on any conversion-path form is its own unticked checkbox — never
required, never bundled with the privacy consent.

<!-- IF:auth.enabled or frontend.lead_capture -->
## Anti-patterns
<!-- /IF -->

<!-- IF:auth.enabled -->
- Password rules revealed only after a failed submit.
- Confirm-password field.
- Asking company size / phone / role at signup (progressive profiling violation).
- Onboarding checklist with manually checkable items.
- Unskippable Tour, or a Tour plus announcement popover in the same session.
- NPS modal on first login or stacked on an error toast.
- Gating features behind leaving a review.
<!-- /IF -->
<!-- IF:frontend.lead_capture -->
- Required budget, company-size or "how did you hear about us" fields on the lead form
  (§Friction log).
- A second lead form, or a bare `tel:` / `mailto:` link outside the channel components.
<!-- /IF -->

See also: [standards/forms-and-validation.md](standards/forms-and-validation.md) ·
<!-- IF:auth.enabled -->
[standards/auth-and-security.md](standards/auth-and-security.md) ·
<!-- /IF -->
[standards/empty-states.md](standards/empty-states.md) ·
[standards/widget-catalog.md](standards/widget-catalog.md) ·
[standards/analytics-and-consent.md](standards/analytics-and-consent.md) ·
[examples/wizard-flow.md](examples/wizard-flow.md)
