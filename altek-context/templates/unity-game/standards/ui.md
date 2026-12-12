# UI

Governs runtime UI: the UI system per screen, screen architecture (MVP on uGUI, MVVM with runtime data binding
on UI Toolkit), the single theme source, UI Toolkit panel rules, uGUI Canvas rules and text. Action maps and
navigation input: [standards/input.md](standards/input.md); text size and contrast floors:
[standards/accessibility.md](standards/accessibility.md); per-frame allocations:
[standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## System choice — this project: {{UI_SYSTEM}}

The 6.3 manual still labels uGUI the runtime *recommendation* and UI Toolkit the *alternative*; screens are
decided with this table, not a blanket default, and the table is re-checked at every editor stream change.

| Screen or need | System | Deciding feature (6.3 comparison page) |
|---|---|---|
| Menus, HUD, settings, inventory in a new project; multi-resolution layouts | UI Toolkit | runtime data binding, USS theming and transitions, dynamic atlas, SVG, RTL and emoji are UI Toolkit-only |
| World-space UI: in-world labels and panels, VR | UI Toolkit (6.2+) | world-space panels; a 2D project that needs sorting layers uses uGUI (no 2D sorting-layer integration) |
| Keyframed Animation Clip or Timeline-driven UI | uGUI | animation integration is uGUI-only |
| Designer-wired serialized `UnityEvent`s, in-scene authoring | uGUI | uGUI-only |
| Third-party uGUI assets or an existing uGUI codebase dominate | uGUI | migration cost of a production-proven base |
| Editor windows and inspectors | UI Toolkit | the manual's Editor recommendation; IMGUI stays only in existing tools |

HARD RULE: one screen, one system — a screen is a UI Toolkit panel or a uGUI Canvas, never both; a `mixed`
project lists every screen with its system in [PROJECT_MAP.md](PROJECT_MAP.md).

## Screen architecture

| System | Pattern | Parts per screen, in `{{ROOT_NAMESPACE}}.UI.<Feature>` |
|---|---|---|
| uGUI | MVP | `…View` (MonoBehaviour: widgets and visuals; raises user actions as C# events, exposes `Show…` setters) behind an `I…View` interface; `…Presenter` (plain C#, `IDisposable`) |
| UI Toolkit | MVVM | `<Screen>.uxml` + `<Screen>.uss`; `…ViewModel` (plain C#, bindable properties, `IDisposable`); `…Screen` (thin MonoBehaviour host) |

HARD RULE: in UI code only Presenters and ViewModels touch the Sim — intents in, Sim events out, per
[architecture/sim-view-separation.md](architecture/sim-view-separation.md); Views, screen hosts, UXML and USS
never reference a Sim type.

- Presenters and ViewModels hold no `GameObject`, `Component` or `VisualElement` reference: Edit Mode tests
  build them with `new`, a fake view and a plain Sim ([development/testing.md](development/testing.md)).
- One Presenter or ViewModel per screen; screens never read each other's ViewModels — shared data comes from
  the Sim or a service.
- The composition root or scene installer builds each Presenter or ViewModel with its Sim dependencies and
  hands it to the screen host through `Initialize(...)`; the host calls its `Dispose()` in `OnDestroy`.
- A uGUI View wires `Button.onClick` to its own methods only (Inspector, or `AddListener` in `OnEnable` and
  `RemoveListener` in `OnDisable`); a serialized `UnityEvent` never targets a Presenter, service or Sim.
<!-- IF:unity.multiplayer -->
- UI state is never synchronised: each client builds its UI from its own Sim state; a UI intent reaches the
  server through the adapter ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
<!-- /IF -->

```csharp
using System;
using Unity.Properties;
using UnityEngine.UIElements;
using {{ROOT_NAMESPACE}}.Sim.Economy;                        // IWalletState, GoldChanged

namespace {{ROOT_NAMESPACE}}.UI.Hud
{
    [GeneratePropertyBag]                                   // compile-time property bag, no reflection
    public sealed class HudViewModel : INotifyBindablePropertyChanged, IDisposable
    {
        private readonly IWalletState _wallet;
        private int _gold;

        public HudViewModel(IWalletState wallet)
        {
            _wallet = wallet;
            _gold = wallet.Gold;
            _wallet.Changed += OnWalletChanged;
        }

        public event EventHandler<BindablePropertyChangedEventArgs> propertyChanged;
        [CreateProperty] public int Gold => _gold;          // UXML binds data-source-path="Gold"
        public void Dispose() => _wallet.Changed -= OnWalletChanged;

        private void OnWalletChanged(GoldChanged e)
        {
            if (_gold == e.NewAmount) { return; }
            _gold = e.NewAmount;
            propertyChanged?.Invoke(this, new BindablePropertyChangedEventArgs(nameof(Gold)));
        }
    }

    public interface IHudView { event Action PauseClicked; void ShowGold(int amount); }   // uGUI MVP seam
}
```

## Theme — one source

| System | Source | Consumers |
|---|---|---|
| UI Toolkit | USS custom properties in `Assets/_Project/UI/Theme/Tokens.uss` (`--color-accent`, `--space-2`, `--font-size-body`), imported by the theme style sheet (`.tss`) of every `PanelSettings` | screen USS reads `var(--…)` only |
| uGUI | one `UITheme` ScriptableObject (`Default_UITheme`): semantic colours (`Accent`, `Danger`, `PanelBackground`), TMP font assets, type and spacing scales, UI sound clips | `ThemedImage`, `ThemedText`, `ThemedSound` appliers on control prefabs |
| mixed | `UITheme` is the source; an Editor generator writes `Tokens.uss` from it (header `/* generated from Default_UITheme */`) | both of the above |

HARD RULE: screen USS and uGUI screen prefabs contain no literal colour, font size or spacing value — each
comes from the theme tokens or a `UITheme` applier.

- Theme variants (high contrast, colour-blind palettes, larger text) are alternative token sets — another
  `.tss` or `UITheme` asset (`HighContrast_UITheme`). Swapping that one asset at runtime re-themes every
  screen; the swap is the theme's acceptance test. Which modes must exist:
  [standards/accessibility.md](standards/accessibility.md) §3.
- Every interactive control has normal, hover, pressed, selected and disabled states from the theme (USS
  `:hover`, `:active`, `:focus`, `:disabled`; uGUI `Selectable` transitions) and plays a theme sound.
- Controls come from one library — uGUI control prefabs and their variants
  ([standards/prefab-conventions.md](standards/prefab-conventions.md)), UXML templates in `UI/Common/`; a new
  screen composes library controls, names its first focused element and keeps focus visible.
- UI input — whether an `EventSystem` exists and which input module it carries — is owned by
  [standards/input.md](standards/input.md) §7; with uGUI present that `EventSystem` lives in `S_Persistent`.

<!-- IF:unity.ui in (uitk, mixed) -->
## UI Toolkit rules

| Topic | 6000.3 LTS (baseline) | 6000.5 and later |
|---|---|---|
| Host | `UIDocument`; bind in `OnEnable` | `PanelRenderer` + `RegisterUIReloadCallback`; `UIDocument` deprecated (6.6) |
| Text generator | Advanced Text Generator opt-in: on project-wide when localization, RTL or emoji is in scope | default (6.5) |

- The host sits behind one `IPanelHost` seam (`Root`, `RootRebuilt` event), so moving to `PanelRenderer`
  changes one file. Only the host queries elements (`Q<T>(name)`, `const` names), sets `root.dataSource` and
  wires `Button.clicked`.
- Data sources are `[GeneratePropertyBag]`, bind `[CreateProperty]` properties (never fields) and implement
  `INotifyBindablePropertyChanged` or `IDataSourceViewHashProvider` — otherwise bindings run every frame.
- UXML bindings state `binding-mode` (default `TwoWay`): `ToTarget` for displays, `ToTargetOnce` for static
  labels, `TwoWay` only on input controls; `EveryUpdate` only for per-frame values (timer, fill bar),
  never in list items (kit heuristic); `WhenDirty` + `MarkDirty()` on settings screens; one converter group.
- Lists longer than one screen: `ListView`/`TreeView`, `FixedHeight` virtualization, explicit
  `fixedItemHeight`, item callbacks that depend only on the item; a `ScrollView` holds ≤ 50 children (kit
  heuristic).
- Hide with `display: none` (frequent toggles) or `RemoveFromHierarchy()` (rare dialogs), never `opacity: 0`
  or an off-screen `translate`; a pooled element unregisters its callbacks before release.
- Animate only `translate`, `scale`, `rotate` and colours, never `top`/`left`/`width`/`height` per frame; set
  `UsageHints.DynamicTransform` on movers (`GroupTransform` on a parent of many) before they join the panel.
- Batching: ≤ 8 distinct textures per batch; static sprites in a Sprite Atlas; dynamic atlas max 4096 on PC
  and 2048 on mobile and web; masks nest ≤ 2 levels (kit heuristic; 7 is the stencil limit); mobile and web
  use 9-slice sprites instead of rounded corners and borders.
- One `PanelSettings` per panel class (`PS_HUD`, `PS_Menu`, `PS_World`): explicit Scale Mode (Scale With
  Screen Size for HUD and menus), Reference Resolution = design resolution, a documented `sortingOrder`, and
  `vertexBudget` from a Frame Debugger measurement.
- World-space panels (6.2+): Size Mode `Dynamic` (`Fixed` when the UXML has no intrinsic size), one
  project-wide Pixels Per Unit (default 100), a dedicated Physics layer for interaction, Max Interaction
  Distance ≤ 30 m (kit heuristic).
- `schedule.Execute` is for one-shot deferred work (focus after layout); a scheduler copying data into
  elements every frame is forbidden — bindings synchronise.
- Text: one Text Settings asset per `PanelSettings` with its fallback chain; dynamic font assets only (the
  Advanced Text Generator does not support static ones).
- Reference screen: [examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md).
<!-- /IF -->

<!-- IF:unity.ui in (ugui, mixed) -->
## uGUI Canvas rules

| Topic | Rule |
|---|---|
| Canvas split | by update rate — static chrome, on-change panels and per-frame elements (timers, bars, markers) on separate nested Canvases; one changed element rebuilds its whole Canvas |
| Raycasts | `Raycast Target` off by default, on only for interactive graphics; a `GraphicRaycaster` only on Canvases with interactive elements |
| Hide and show | `Canvas.enabled = false` (keeps its geometry, no rebuild), not `SetActive(false)` on the Canvas object |
| Layout groups | none on elements that change at runtime — anchors instead; a layout group that arranges once is disabled after the first layout |
| Animation | a UI `Animator` dirties its Canvas every frame: animated elements get their own nested Canvas and the `Animator` is disabled when idle |
| Lists | pooled item Views, no `Instantiate` per row on refresh |
| Cameras | Screen Space - Camera and World Space Canvases have `worldCamera` assigned |
| Full-screen UI | the 3D scene camera and the Canvases behind a full-screen menu are disabled while it is open |
| Text | `TMP_Text` only; legacy `UnityEngine.UI.Text` is not used |
<!-- /IF -->

## Text and packages

- TextMeshPro ships inside `com.unity.ugui` since 2.0.0 (2023-03-08); uGUI is a core package (2.0 on 6000.3),
  never pinned, and `"com.unity.textmeshpro"` never appears in `Packages/manifest.json`.
<!-- IF:unity.localization -->
- Localized strings, font fallback, RTL: [standards/localization.md](standards/localization.md).
<!-- /IF -->

## Anti-patterns

- `Update()` in a View, Presenter or ViewModel comparing Sim values — a Sim event or a binding.
- `label.text = $"` or `.SetText(` in per-frame code — a binding or a change-only update.
- `<ui:DataBinding` without `binding-mode`; `EveryUpdate` in `bindItem` — explicit mode; `OnSourceChanged`.
- `style.opacity = 0` to hide; `style.top =` or `style.width =` per frame — `display: none`; `translate`.
- `usageHints` set after `Add(`; `new ScrollView(` filled from a data list — hints first; `ListView`.
- `Q<` or `Query<` outside the screen host; `using {{ROOT_NAMESPACE}}.Sim` in a View or host — a binding.
- `StandaloneInputModule`, a second `EventSystem` — the UI input rule of [standards/input.md](standards/input.md) §7.
- `"com.unity.textmeshpro"` in the manifest; `UnityEngine.UI.Text` — TMP from `com.unity.ugui`.
- `color: #`, `rgb(` or a literal `font-size:` in screen USS; a hand-set colour on a screen prefab — tokens.
- `SetActive(false)` on a Canvas root to hide it — `Canvas.enabled = false`.
- A `UIDocument` and a `Canvas` rendering parts of one screen — one system per screen.

## Sources

Unity Manual 6.3 — [Comparison of UI systems](https://docs.unity3d.com/6000.3/Documentation/Manual/UI-system-compare.html) · [Runtime data binding](https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-runtime-binding.html) · [Binding modes and update triggers](https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-runtime-binding-mode-update.html) · [World Space UI](https://docs.unity3d.com/6000.3/Documentation/Manual/ui-systems/world-space-ui.html) ·
[UI Toolkit for advanced Unity developers](https://docs.unity3d.com/6000.3/Documentation/Manual/best-practice-guides/ui-toolkit-for-advanced-unity-developers/bpg-uiad-index.html) · [Performance consideration for runtime UI](https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-performance-consideration-runtime.html) · [Advanced Text Generator](https://docs.unity3d.com/6000.3/Documentation/Manual/ui-systems/enable-and-use-atg.html).
Unity Manual 6.6 — [UI Document component, migration to Panel Renderer](https://docs.unity3d.com/6000.6/Documentation/Manual/UIE-create-ui-document-component.html). Packages — [uGUI 2.7 changelog (TMP merged in 2.0.0)](https://docs.unity3d.com/Packages/com.unity.ugui@2.7/changelog/CHANGELOG.html) · [InputSystemUIInputModule (Input System 1.20)](https://docs.unity3d.com/Packages/com.unity.inputsystem@1.20/api/UnityEngine.InputSystem.UI.InputSystemUIInputModule.html).
Guides — [Design Patterns (Unity 6): MVP, MVVM](https://learn.unity.com/course/design-patterns-unity-6) · [User interface design and implementation in Unity](https://unity.com/resources/user-interface-design-and-implementation-in-unity) · [Optimize for mobile, XR and the web (Unity 6 e-book)](https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6).

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/input.md](standards/input.md) · [standards/accessibility.md](standards/accessibility.md) ·
[standards/events-and-messaging.md](standards/events-and-messaging.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md)
