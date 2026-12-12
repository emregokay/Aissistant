# Step-up on the client

> Template note (delete on generation): generate this doc when `auth.step_up_levels` is true.

Step-up bugs live in races (double 403s, a replay that re-mints a key) and in copy that asks twice.

The SERVER decides; the client reacts to `403 STEP_UP_REQUIRED { level }` and never pre-judges. There is ONE controller seam, called only by the client's replay path. A screen never catches the code.

## HIGH (one-time code)

- A TOTP dialog: a one-time-code field that submits on the 6th digit, focus in the field even over the refused action's own dialog.
- Concurrent 403s share ONE ceremony, and the first stamp replays all of them once.
- A wrong code is the field's error. Cancel or Esc rejects with an `AbortError` that screens and the toast helper treat as silence.
- A second 403 after a replay is the request's error, never a loop.
- HIGH READS never refetch on window focus (the dialog would open with nobody asking) and, when dismissed, leave "not shown" with "verify again".

## CRITICAL (hardware key signature)

- A signature dialog RESTATES the parked request (the screen's `summary`, else method and path, plus the reason from the body) and asks for nothing: no second confirm, no second reason.
- The browser half lives in one lazy module; lint bans `navigator.credentials` elsewhere.
- Options are fetched as the dialog opens, so the press goes straight to the prompt. The dialog is locked while the prompt is open.
- A cancelled prompt shows "signature not obtained" with retry over the SAME options (≤ 4 minutes old, else refetched).
- Concurrent CRITICAL requests QUEUE, one dialog at a time, each minting options only when pressed.
- The assertion rides one replay (`X-Action-Assertion`, single use, same bytes, same `Idempotency-Key`) and is never stored, logged or placed in a URL.
- A missing-keys state ("at least two hardware keys needed: 1/2" + link) never resolves.

## Tests

Tests fake the authenticator in test code only; no fake or hook reaches `src/`.

## Secrets shown once

A credential value appears exactly once, in the response that created it, as read-only mono text with a copy button, held by the component that shows it and dropped on acknowledgement (`gcTime: 0`). A secret field is for entering, never for showing.

## Anti-patterns

- `catch (e) { if (e.code === "STEP_UP_REQUIRED") … }` in a screen.
- A second confirm after the signature.
- A toast "verification failed" after the person pressed Cancel.
- `refetchOnWindowFocus` on a HIGH read.

See also: [standards/auth-and-security.md](standards/auth-and-security.md) · [standards/critical-actions.md](standards/critical-actions.md) · [standards/write-safety.md](standards/write-safety.md)
