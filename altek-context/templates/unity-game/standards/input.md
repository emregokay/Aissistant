# Input

How player input enters the game: the Input System package, the project-wide actions asset, the context
service, devices and prompts, rebinding, UI input modules and input tests. What an intent is and how the Sim
receives it is owned by [architecture/sim-view-separation.md](architecture/sim-view-separation.md); the
remapping requirement and other accessibility floors by
[standards/accessibility.md](standards/accessibility.md).

## 1. Package and settings

| Setting | Value |
|---|---|
| Package | `com.unity.inputsystem` 1.20.x — the 6000.3 LTS released line, pinned exactly per [standards/project-settings.md](standards/project-settings.md) (registry 1.20.0, 2026-07-21; changelog 1.20.1, 2026-08-21). 6.7.0 is the editor-numbered line for 6000.7 and is never pinned on 6000.3 |
| Player > Active Input Handling | `Input System Package (New)`; `Both` and `Input Manager (Old)` are forbidden |
| Actions | ONE project-wide actions asset (Project Settings > Input System Package), read at runtime as `InputSystem.actions` |
| Update Mode | `Process Events In Dynamic Update` (default): actions are read in `Update` |
| Test references | `Unity.InputSystem` + `Unity.InputSystem.TestFramework` ([standards/assemblies.md](standards/assemblies.md)) |

HARD RULE: the legacy `UnityEngine.Input` class is never called — `Input.GetKey(`, `Input.GetAxis(`,
`Input.GetButton(`, `Input.mousePosition` and `Input.touches` appear nowhere; with Active Input Handling
set to the Input System package they throw at runtime.

## 2. The actions asset

| Element | Convention | Example |
|---|---|---|
| Action map | one per input context, PascalCase noun | `Gameplay`, `UI`; an extra map (`Vehicle`) only when its bindings differ |
| Action | PascalCase verb | `Move`, `Look`, `Interact`, `Pause`; `UI` map: `Navigate`, `Submit`, `Cancel`, `Point`, `Click` |
| Control scheme | one per device family | `Keyboard&Mouse`, `Gamepad`; `Touch` on mobile |
| Binding | ≥ 1 per action per shipped scheme | `Interact` → `<Keyboard>/e` and `<Gamepad>/buttonSouth` |

- Interactions (`Hold`, `Tap`, `MultiTap`) and processors (`StickDeadzoneProcessor`,
  `InvertVector2Processor`, `ScaleVector2Processor`) are set on bindings in the asset; code never times a
  press or applies a deadzone. Keep the `InputSettings` defaults until a playtest shows otherwise:
  deadzone 0.125–0.925, hold 0.4 s, press point 0.5 (package defaults; unverified).
- The "Generate C# Class" wrapper is never instantiated next to `InputSystem.actions`: every wrapper
  instance is its own copy of the asset, so enabled maps and binding overrides would diverge.
- Actions are resolved once at initialization — `asset.FindAction("Gameplay/Move", throwIfNotFound: true)`
  — and cached as `InputAction` fields; a string lookup inside a per-frame method is a defect.

## 3. Contexts and the input service

`IInputService` (Core, bound in the composition root) is the single owner of enabled maps and cursor state.

```csharp
namespace {{ROOT_NAMESPACE}}.Core
{
    public enum InputContext { Gameplay, UI }                    // projects append contexts (Vehicle, ...)

    public interface IInputService
    {
        InputContext Current { get; }
        string ActiveScheme { get; }                             // "Keyboard&Mouse" | "Gamepad" | "Touch"
        event System.Action<string> ActiveSchemeChanged;         // prompts and glyphs refresh on this
        void Push(InputContext context);                         // enables only that context's maps
        void Pop();                                              // restores the context underneath
    }
}
```

| Context | Enabled maps | Cursor | Pushed by |
|---|---|---|---|
| `Gameplay` | `Gameplay` | mouse-look games: `CursorLockMode.Locked`, hidden; pointer-driven games: `Confined`, visible | session start |
| `UI` | `UI` | `CursorLockMode.None`, visible | pause, menus, dialogs, loading screen ([architecture/scene-flow.md](architecture/scene-flow.md)) |

HARD RULE: only `IInputService` enables or disables action maps and writes `Cursor.lockState` or
`Cursor.visible`; two maps that bind the same control (`Pause` on Esc/Start in `Gameplay`, `Cancel` in
`UI`) are never enabled together.

- Boot order: load binding overrides (§6), disable every map (project-wide actions can start enabled),
  then push the first context.
- Contexts form a stack: a menu opened over gameplay pushes `UI` and pops on close; callers never assume
  which context lies underneath.

## 4. Reading gameplay input

- One `GameplayInputRelay` (View) per local player reads the `Gameplay` map in `Update`: continuous
  actions with `ReadValue<Vector2>()`, discrete ones with `WasPressedThisFrame()`. It converts Unity types
  to Sim values (`Vector2` → `float2`) and calls Sim intent methods.
- The relay's logic is a plain class, `GameplayInputReader`, that receives the `InputActionAsset` and the
  intent target through its constructor; the MonoBehaviour only calls `Poll()` once per frame, and tests
  drive the plain class.
- UI presenters read the `UI` map only; every `performed +=` has its `-=` in `OnDisable`
  ([standards/events-and-messaging.md](standards/events-and-messaging.md)).
- Actions are never read in `FixedUpdate`: a `WasPressedThisFrame()` read there is lost or repeated on
  frames with zero or several fixed steps.
- Local split-screen uses `PlayerInputManager` + one `PlayerInput` per player (own actions copy, own
  paired devices); single-player scenes contain no `PlayerInput`.

HARD RULE: the `Gameplay` map is read in exactly one place per local player — `GameplayInputRelay`; no
other component reads gameplay actions or subscribes to their callbacks.

## 5. Devices and prompts

- Gamepad from day one: an action lands with its `Keyboard&Mouse` and `Gamepad` bindings in the same
  change, and every screen is completable with a gamepad alone through the `UI` map (`Navigate`,
  `Submit`, `Cancel`).
- Button hints come from `action.GetBindingDisplayString(group: scheme)` for the active scheme, and glyph
  sprites are looked up by the binding's `effectivePath`, so hints follow rebinding and device switches;
  hard-coded key names ("Press E") are forbidden.
- `InputSystem.onDeviceChange` reporting `InputDeviceChange.Disconnected` for the active gamepad pushes
  `UI` and shows a reconnect prompt.
<!-- IF:unity.platform.mobile -->
- Touch goes through actions too: `<Touchscreen>` bindings, `OnScreenStick`/`OnScreenButton`, and
  `EnhancedTouch` (after `EnhancedTouchSupport.Enable()`) for gestures; the `Touch` scheme ships and is
  tested. Device limits: [platforms/mobile.md](platforms/mobile.md).
<!-- /IF -->
<!-- IF:unity.steam or unity.platform.steam -->
- Steam Deck Verified needs full controller support, correct glyphs and the Steamworks on-screen keyboard
  for text entry; the thresholds live in [platforms/steam.md](platforms/steam.md).
<!-- /IF -->

## 6. Rebinding

- Which actions must be rebindable, and from which build, is owned by
  [standards/accessibility.md](standards/accessibility.md) §4; rebinding lives on an in-game Controls screen.
- Interactive rebinding: disable the action's map, run `action.PerformInteractiveRebinding(bindingIndex)`
  with `.WithCancelingThrough("<Keyboard>/escape")`, `.OnComplete(...)`, `.OnCancel(...)` and `.Start()`,
  `Dispose()` the operation in both callbacks, then restore the maps through `IInputService`.
- A new binding already used by another action of the same map triggers a swap prompt; one control never
  drives two actions of one map.
- Persistence: `InputSystem.actions.SaveBindingOverridesAsJson()` after every change, stored in
  `settings.device.json` (device-local, never uploaded —
  [standards/save-system.md](standards/save-system.md)); `LoadBindingOverridesFromJson(json)` at boot;
  Reset uses `RemoveBindingOverride(index)` or `RemoveAllBindingOverrides()`.
- Sensitivity and invert-Y are processor overrides on the bindings and persist in the same JSON.

HARD RULE: binding changes are Input System binding overrides on `InputSystem.actions`, persisted with
`SaveBindingOverridesAsJson()` — never a hand-written key map (`KeyCode` or `Key` values in code or save
data).

## 7. UI input

- uGUI or mixed scenes: exactly one `EventSystem`, carrying `InputSystemUIInputModule` whose actions
  asset is the project-wide asset (`UI` map); `StandaloneInputModule` is forbidden. Pure UI Toolkit scenes
  carry no `EventSystem` — UI Toolkit creates a default one ([standards/ui.md](standards/ui.md)).
- `OnMouseDown`, `OnMouseDrag` and `OnMouseUp` are not used: on 6000.3 they do not fire under the Input
  System (support arrived in 6.4). World clicks use `IPointerClickHandler` + `PhysicsRaycaster`, or a
  raycast from the `Point` action.

## 8. Tests

- Input tests derive from `InputTestFixture`: each test runs against an isolated Input System instance
  that is restored at teardown; devices are created in the test (`InputSystem.AddDevice<Gamepad>()`) and
  driven with `Press`, `Release` and `Set` — never a physical device.
- Required tests: every gameplay action reaches its intent from both `Keyboard&Mouse` and `Gamepad`;
  `Push`/`Pop` enable exactly the expected maps; an override JSON round-trip (save → reset → load)
  restores the same `effectivePath` values. Placement and cadence:
  [development/testing.md](development/testing.md).

```csharp
public sealed class GameplayInputReaderTests : InputTestFixture
{
    [Test]
    public void GamepadSouth_CallsInteractOnce()
    {
        var gamepad = InputSystem.AddDevice<Gamepad>();
        var target = new FakeIntentTarget();
        var reader = new GameplayInputReader(TestActions.CreateCopy(), target);   // Gameplay map enabled
        Press(gamepad.buttonSouth);
        reader.Poll();
        Assert.That(target.InteractCalls, Is.EqualTo(1));
    }
}
```

## Anti-patterns

- `Input.GetKey(`, `Input.GetAxis(`, `Input.GetButton(`, `Input.mousePosition`, `Input.touches` — actions
  from `InputSystem.actions`.
- `StandaloneInputModule`, or a second `EventSystem` — one `EventSystem` + `InputSystemUIInputModule`.
- `FindAction(` or `actions["…"]` inside `Update` — resolve once, cache the `InputAction`.
- `new …Controls()` (generated wrapper) next to `InputSystem.actions` — one runtime asset.
- `.Enable()`/`.Disable()` on an action map, or `Cursor.lockState =`, outside the input service —
  `Push`/`Pop`.
- `performed +=` in a gameplay MonoBehaviour other than the relay — route through `GameplayInputRelay`.
- `WasPressedThisFrame()` in `FixedUpdate` — read in `Update`.
- `OnMouseDown(`, `OnMouseDrag(`, `OnMouseUp(` — pointer handlers or a `Point` raycast.
- Prompt text with a fixed key name ("Press E") — `GetBindingDisplayString`.
- `PlayerPrefs.SetString(` holding bindings, or `KeyCode` fields in settings — override JSON in
  `settings.device.json`.

## Sources

- [Input System 1.20 changelog](https://docs.unity3d.com/Packages/com.unity.inputsystem@1.20/changelog/CHANGELOG.html) · [Input System 6.7 changelog and manual](https://docs.unity3d.com/Packages/com.unity.inputsystem@6.7/changelog/CHANGELOG.html)
- [InputSystemUIInputModule (1.20)](https://docs.unity3d.com/Packages/com.unity.inputsystem@1.20/api/UnityEngine.InputSystem.UI.InputSystemUIInputModule.html) · [UI Toolkit runtime event system](https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-Runtime-Event-System.html)
- [Unity 6000.3 released packages](https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html) · [Edit Mode vs Play Mode tests](https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html)
- [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/) · [Steamworks — Steam Deck compatibility review](https://partner.steamgames.com/doc/steamdeck/compat)

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/accessibility.md](standards/accessibility.md) · [standards/ui.md](standards/ui.md) ·
[standards/save-system.md](standards/save-system.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md) · [development/testing.md](development/testing.md)
