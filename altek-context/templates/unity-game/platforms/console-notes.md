# Console notes

Engine-side behaviours that console certification tests — the NDA boundary, suspend and resume, users and
saves, controller-only play, accessibility, patching — written from public sources only. Not here: the save
pipeline ([standards/save-system.md](standards/save-system.md)), devices and prompts
([standards/input.md](standards/input.md)) and frame budgets
([standards/performance-budgets.md](standards/performance-budgets.md), console column).

## 1. NDA boundary

| Source | Public | Where it lives |
|---|---|---|
| Xbox: GDK documentation, Xbox Requirements (XR), Xbox Accessibility Guidelines | yes (Microsoft Learn) | cited by ID and link |
| PlayStation TRC, Nintendo guidelines and lot-check | no | the platform holder's portal; the repository names an item by internal ticket ID only |
| Console SDKs, build modules, dev-kit tools and their logs | no | machines provisioned under the platform agreement |

HARD RULE: no NDA material — requirement text, SDK documentation, dev-kit screenshots or logs — enters
`ai-context/`, code comments, issues or any CI log readable outside the platform agreement.

- A console limit (memory, patch size, frame rate) is recorded in the console column of
  [PROJECT_MAP.md](PROJECT_MAP.md) as a value with its ticket ID, never as quoted requirement text.
- Console build modules come from the platform holder's developer programme; console jobs run only on the
  provisioned runners of [operations/ci-pipeline.md](operations/ci-pipeline.md).
- Xbox numbers below are never reused as PlayStation or Nintendo limits.

## 2. Suspend, resume and focus

Public reference (Xbox GDK, XR-052): a title is suspended on Instant-on power-off or after 10 minutes out of
focus; save handles cannot be reused across a suspend-resume boundary; a power loss drops every save
operation in flight. PlayStation and Nintendo publish no numbers.

| Event | The game |
|---|---|
| `Suspending` | pauses the Sim, runs `ISaveService.FlushNow()` (budget in [standards/save-system.md](standards/save-system.md) §5), closes every platform save handle, stops network sends |
| `Resuming` | opens new save handles, loads the newest save from the platform before play continues, re-checks the signed-in user and the network; a multiplayer session lost meanwhile ends with a message on the menu |
| `FocusChanged(false)` — system overlay or guide | pauses gameplay input and time-critical play; no save, no scene load |
| `ActiveUserChanged` — sign-out or user switch | returns to the title screen and drops every per-user object (§3) |

```csharp
using System;

namespace {{ROOT_NAMESPACE}}.Core
{
    // One implementation per console platform package; PC and mobile raise the same events from
    // OnApplicationPause and OnApplicationFocus, so the handlers are shared.
    public interface IPlatformLifecycle
    {
        event Action Suspending;          // handlers finish synchronously before returning
        event Action Resuming;
        event Action<bool> FocusChanged;  // false = overlay or constrained mode
        event Action ActiveUserChanged;
    }
}
```

HARD RULE: a platform save handle opened before a suspend is never used after it — `Resuming` opens a new
one.

- Every release candidate passes the lifecycle matrix on a dev kit (kit heuristic): suspend during a save
  write, a scene load, an online session and a video; resume after 1 min and after ≥ 10 min. Each case
  resumes without data loss, a hang or a stale online state.

## 3. Users and saves

- The platform save system is the save store, lock owner and conflict resolver on console
  ([standards/save-system.md](standards/save-system.md) §6); the game never draws its own "keep local or
  cloud" dialog.
- Every save, achievement, entitlement and presence call names the active platform user;
  `ActiveUserChanged` discards the previous user's profile, save cache and tokens.

| Xbox Game Saves (public GDK) | Value |
|---|---|
| Storage per user per title | 256 MB |
| `XGameSave` container update | ≤ 16 MB per update, applied atomically |
| `XGameSaveFiles` file | ≤ 64 MB per file |
| Names | container ≤ 256 characters, file ≤ 65 characters |
| Lock | one device per user and title at a time |
| Conflict | local and cloud both changed → the system dialog asks the player; the game reloads the choice |
| Upload after exit | about 10–30 s — the flush on `Suspending`, not the exit, is the last safe point |

HARD RULE: save data depends only on the user and the title — never on DLC, shared content or local-only
storage — and roams across every console and PC of the same title (Xbox XR-052); no code path overwrites a
cloud save without the player's choice.

## 4. Controller-only play

- Every flow — first boot, settings, store, error and reconnect screens — completes with the platform
  controller alone ([standards/input.md](standards/input.md) §5), and focus is always visible
  ([standards/ui.md](standards/ui.md)).
- No console screen depends on a pointer: hover-only tooltips, drag-only interactions and cursor-driven menus
  get a focus or button equivalent before a console build ships.
- Prompts use the running platform's glyphs and button names through the binding display path of
  [standards/input.md](standards/input.md) §5; a console build never shows another platform's glyphs.
- A controller disconnect pauses play and raises the reconnect prompt of standards/input.md in menus as
  well as in gameplay.

## 5. Accessibility

- Text size, contrast, remapping and subtitles follow the console column of
  [standards/accessibility.md](standards/accessibility.md); every screen is checked at 1080p and at 4K output
  on a dev kit.
- Consoles are not `AssistiveSupport` platforms: narration goes through the platform's text-to-speech service
  in the console package, fed by the same `IAccessibleScreen` node data (role, label, value) as
  [standards/accessibility.md](standards/accessibility.md) §7, so every label is written once.

## 6. Patching and certification

- Consoles patch through the platform: no Addressables content updates after submission — every change is
  a full build that goes through submission (Addressables excludes platforms with their own patching from
  content updates).
- The build submitted for certification is a release candidate of
  [operations/versioning-and-release.md](operations/versioning-and-release.md); the build that passes is
  promoted unchanged, and a failed submission is fixed in a new candidate.
- Console crash capture goes through the reporter's console integration
  ([operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md) §2).

HARD RULE: a console build never downloads Addressables bundles or catalogs — content changes ship only as
platform patches.

## Anti-patterns

- Requirement text, SDK documentation or dev-kit logs pasted into `ai-context/`, comments or public CI logs
  — cite an internal ticket ID (§1).
- A platform save handle kept across `Suspending` — close it, open a new one on `Resuming` (§2).
- A game-drawn "keep local or cloud" dialog on console — the system dialog decides (§3).
- Per-user data cached across `ActiveUserChanged` — drop it and return to the title screen.
- A hover-only tooltip, drag-only control or cursor menu in a console build — a focus or button equivalent.
- `CheckForCatalogUpdates`/`UpdateCatalogs` reachable in a console build — platform patch (§6).
- An Xbox value used as a PlayStation or Nintendo limit — record that platform's own value (§1).
- Console jobs on public or shared CI runners — provisioned runners only.

## Sources

- Microsoft — Xbox Accessibility Guideline 101 (text display) — https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/101
- GDK — Understanding the Game Saves sync flow — https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/game-saves-syncing
- GDK — Game Saves storage systems — https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/game-saves-storage-systems
- GDK — XGameSave API overview — https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/xgamesave
- GDK — XGameSaveFiles API overview — https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/xgamesavefiles
- GDK — Game Saves system dialogs — https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/game-save/game-saves-dialogues
- Xbox policy XR-052 — https://learn.microsoft.com/en-us/gaming/gdk/docs/store/policies/xr/xr052
- Addressables 2.6 — Content update builds overview — https://docs.unity3d.com/Packages/com.unity.addressables@2.6/manual/content-update-builds-overview.html

See also: [standards/save-system.md](standards/save-system.md) · [standards/input.md](standards/input.md) ·
[standards/accessibility.md](standards/accessibility.md) ·
[operations/versioning-and-release.md](operations/versioning-and-release.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md)
