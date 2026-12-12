# Notification and Feedback

One snack bar API, one routing table, one copy voice. Feedback is calm, specific, localized and never
duplicated: events get a transient message, states get a banner, decisions get a dialog.

## `showAppSnackBar` — the single transient channel

```dart
// lib/core/widgets/app_snack_bar.dart — contract
import 'package:material_ui/material_ui.dart';

enum AppSnackBarVariant { neutral, success, error, info }
final appMessengerKey = GlobalKey<ScaffoldMessengerState>(); // MaterialApp.router(scaffoldMessengerKey:)

void showAppSnackBar(
  BuildContext? context, // null = after navigation or from a service → root messenger
  String message, {
  AppSnackBarVariant variant = .neutral,
  ({String label, VoidCallback onPressed})? action,
  Duration duration = const Duration(seconds: 4), // 8 s when action != null
}) {
  final messenger = (context == null ? null : ScaffoldMessenger.maybeOf(context)) ?? appMessengerKey.currentState;
  messenger
    ?..hideCurrentSnackBar() // replaces the previous one: at most ONE visible
    ..showSnackBar(SnackBar(
      content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
      behavior: SnackBarBehavior.floating, duration: duration,
      action: action == null ? null : SnackBarAction(label: action.label, onPressed: action.onPressed),
    )); // colors/icon per variant from SnackBarThemeData + tokens — never passed by callers
}
```

- Exactly one `ScaffoldMessenger`: the one `MaterialApp.router` creates, reachable through `appMessengerKey`.
  A snack bar shown after `context.pop()` still appears because it targets the root messenger, which renders
  it in the innermost active `Scaffold`, above FAB and bottom bars.
- Position (floating, bottom) and durations (4 s · 8 s with action) are fixed in the wrapper, never per call.
  Since Flutter 3.38 (2025-11) a `SnackBar` with an `action` no longer auto-dismisses by default; the wrapper
  always passes `duration` and the undo helper runs its own `Timer`, so behaviour never depends on that default.
- The variant is icon + color + text, never color alone ([standards/accessibility.md](standards/accessibility.md)).
- The wrapper also calls `SemanticsService.announce(message, Directionality.of(context) or TextDirection.ltr)`
  so screen readers hear every snack bar once (live-region rules: [standards/accessibility.md](standards/accessibility.md)).

HARD RULE: `SnackBar(`, `ScaffoldMessenger.of(`, `showSnackBar(` and `MaterialBanner(` appear only in
`lib/core/widgets/app_snack_bar.dart` and `lib/core/widgets/offline_banner.dart`; every other call site uses
`showAppSnackBar`, `showUndoSnackBar` or the banner widget.

## Copy contract

- Text is an ARB key resolved through `AppLocalizations`; no literal user-facing string in Dart
  ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)).
- Success = subject + past-tense verb: "Order saved", "Photo uploaded". "Success!", "Done", "Operation
  completed" are rejected.
- Error = the problem + the next step when known: "Couldn't save — check your connection", resolved from
  `Failure.messageKey`; raw server `message`, status codes and stack traces never reach the user
  ([standards/error-handling.md](standards/error-handling.md)).
- ≤ 60 characters, ≤ 2 lines at text scale 2.0, no exclamation marks, no emoji, no app name. Action labels
  are verbs ("Undo", "Retry", "View"); never "OK" on a snack bar.

## Channel routing

| Situation | Channel | Owner |
|---|---|---|
| Mutation succeeded, result visible on screen (toggle, reorder, inline edit) | nothing — the state change is the feedback, plus `AppHaptics.toggle()` | this doc |
| Mutation succeeded, screen is left (create → pop, delete → list) | `success` snack bar on the destination screen | this doc |
| Mutation failed | `error` snack bar + optimistic rollback; the button returns to idle | [architecture/state-management.md](architecture/state-management.md) |
| Field validation (`ValidationFailure.fields`) | inline field errors — never a snack bar | [standards/forms-and-validation.md](standards/forms-and-validation.md) |
| Initial load failed, nothing to show | `AppErrorView` in the body — never a snack bar | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| Refresh failed with data on screen | `error` snack bar, data stays | [standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) |
| Next page failed | footer retry row — never a snack bar | [standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md) |
| Device offline / back online | banner (state), then one `success` "Back online" snack bar | this doc |
| `ForbiddenFailure` | `error` snack bar "You don't have permission to do that" | this doc |
| Force update, maintenance | full-screen gate — never a dialog or snack bar | [architecture/app-startup.md](architecture/app-startup.md) |
| Operation > 3 s (export, upload) | determinate `AppProgress` in place; completion snack bar only if the user left the screen | this doc |

<!-- IF:auth.enabled -->
- `UnauthorizedFailure` after the refresh failed: ONE session-expired dialog, then the sign-in route; no
  snack bar ([standards/session-and-auth.md](standards/session-and-auth.md)).
<!-- /IF -->
<!-- IF:mobile.push -->
- A result arriving while the app is backgrounded is a local notification, never a queued snack bar
  ([standards/push-notifications.md](standards/push-notifications.md)).
<!-- /IF -->

HARD RULE: one event = one notification. Interceptors and repositories never show UI; the view model emits
one state transition per request and the screen renders one surface for it. Two surfaces for one request
(snack bar + inline error, dialog + snack bar) are a defect.

## Confirmation dialogs

```dart
// lib/core/widgets/app_dialog.dart — contract
Future<bool> confirmAppDialog(
  BuildContext context, {
  required String title,        // ≤ 1 line: "Delete order #1042?"
  required String message,      // ≤ 2 sentences: what happens, whether it can be undone
  required String confirmLabel, // the verb + object: "Delete order" — never "OK"/"Yes"
  bool destructive = false,     // confirm button in colors.error; Cancel keeps default focus
}) async =>
    await showAdaptiveDialog<bool>(
      context: context,
      builder: (_) => AppDialog(title: title, message: message, confirmLabel: confirmLabel, destructive: destructive),
    ) ?? false;
```

| Confirm when | Do not confirm when |
|---|---|
| the action is irreversible (permanent delete, send, payment, sign out everywhere) | the action is reversible in place (toggle, reorder) |
| it affects > 1 record or another person | it has an undo snack bar (soft delete, archive) |
| leaving a dirty Form/ModalFlow (`PopScope` → "Discard changes?") | the form is clean |

- Two buttons max, Cancel first; `barrierDismissible: true` until the confirm is pending, then the dialog
  locks (`PopScope(canPop: false)`) and the confirm `AppButton` shows `loading`. Pending work stays in the
  view model; the dialog pops with `true` and the screen shows the outcome.
- Width capped at `tokens.dialogMaxWidth` (560 dp); the title is a semantic heading.

HARD RULE: a destructive confirmation names the verb and the object in `confirmLabel` ("Delete 3 photos");
"OK", "Yes", "Confirm" and "Continue" are rejected on destructive dialogs.

## Undo (5 s contract)

```dart
// lib/core/widgets/app_snack_bar.dart — soft-destructive helper; commit is driven by OUR timer, not by dismissal
void showUndoSnackBar(BuildContext? context, String message, {required VoidCallback onUndo, required VoidCallback onCommit}) {
  var undone = false;
  final timer = Timer(const Duration(seconds: 5), () { if (!undone) onCommit(); });
  showAppSnackBar(context, message, duration: const Duration(seconds: 5),
      action: (label: 'Undo', onPressed: () { undone = true; timer.cancel(); onUndo(); }));
}
```

- Soft-destructive actions (archive, remove from list, mute, bulk status change) apply optimistically in the
  view model, call `showUndoSnackBar`, commit to the server when the timer fires and roll back on Undo
  ([architecture/state-management.md](architecture/state-management.md)).
- Leaving the screen does not cancel the commit: the timer lives in the helper and the view model stays alive
  for the 5 s (`keepAlive`). A second soft delete within 5 s commits the first immediately.

HARD RULE: soft-destructive = optimistic apply + 5 s undo snack bar; hard-destructive (permanent delete,
payment, send) = `confirmAppDialog`. An action is never both, and a permanent delete never relies on undo.

## Offline banner

- `OfflineBanner` (`lib/core/widgets/offline_banner.dart`; its place among the `App.builder` wrappers:
  [architecture/app-startup.md](architecture/app-startup.md)) is mounted exactly once in `MaterialApp.router(builder:)`
  above the `Navigator`: a 40 dp strip in `tokens.warningContainer` that pushes content down, with no dismiss button.
  While shown it pads the status-bar inset itself and hands its child `MediaQuery.removePadding(removeTop: true)`;
  otherwise every screen under it adds the same inset a second time.
- It shows when `NetworkStatus` has been `offline` for ≥ 2 s (debounce) and hides when the reachability
  probe confirms `online`; recovery shows one "Back online" `success` snack bar and triggers the screens'
  auto-retry ([standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)). While the
  banner is visible a `NetworkFailure` on a screen with data shows no extra snack bar.
<!-- IF:mobile.offline=offline-first -->
<!-- IF:mobile.profile=enterprise -->
- Pending-sync count and conflict indicators extend the banner: [standards/offline-first-sync.md](standards/offline-first-sync.md).
<!-- /IF -->
<!-- /IF -->

HARD RULE: offline and other app-wide states (read-only mode, maintenance warning) are banners mounted once
in the app builder, never snack bars and never per-screen widgets.

## Success feedback and haptics

| Outcome | Feedback |
|---|---|
| In-place toggle (favorite, switch) | state change + `AppHaptics.toggle()`; no snack bar |
| Form submitted, screen left | `AppHaptics.success()` + `success` snack bar on the destination |
| Form submitted, screen stays (settings autosave) | inline "Saved" `labelSmall` beside the field for 2 s; no snack bar |
| Mutation failed | `AppHaptics.error()` once + `error` snack bar; never a haptic per retry |

Haptic vocabulary and limits (one cue per action, user-toggleable, never the only feedback):
[standards/motion-and-haptics.md](standards/motion-and-haptics.md).

## Anti-patterns

- `ScaffoldMessenger.of(context).showSnackBar(SnackBar(` in `lib/features/`; `SnackBar(backgroundColor:`.
- `content: Text('Success!')`, `Text(e.toString())`, `Text(failure.cause.toString())`.
- A snack bar for a failed initial load while the body shows a blank area; a snack bar and an inline error
  for the same request; an interceptor that calls `showAppSnackBar`.
- `confirmLabel: 'OK'` on a destructive dialog; `showDialog(` in a feature; three dialog buttons.
- An undo snack bar on a permanent delete; an undo `Timer` cancelled in `dispose` (kills the commit).
- `OfflineBanner(` inside a screen; a "No internet" snack bar; `HapticFeedback.` outside `AppHaptics`.

See also: [standards/error-handling.md](standards/error-handling.md) ·
[standards/loading-empty-error-states.md](standards/loading-empty-error-states.md) ·
[standards/component-system.md](standards/component-system.md) ·
[standards/motion-and-haptics.md](standards/motion-and-haptics.md) ·
[standards/background-and-lifecycle.md](standards/background-and-lifecycle.md)
