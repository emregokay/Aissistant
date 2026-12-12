# UI Toolkit screen example — MVVM with runtime data binding

Reference UI Toolkit screen for the crafting feature of
[examples/feature-example.md](examples/feature-example.md): theme tokens, UXML with explicit binding modes,
a bindable ViewModel, the thin `CraftingScreen` host behind `IPanelHost`, and a UI Test Framework test.
The rules are [standards/ui.md](standards/ui.md). C# snippets show the type only (namespace = folder).

## 1. Files

| File under `Assets/_Project/` | Role |
|---|---|
| `UI/Theme/Tokens.uss` | the only literal colours, sizes and spacing |
| `UI/Theme/Default.tss`, `UI/Theme/HighContrast.tss` | theme style sheets: Unity's default theme + one token set |
| `UI/PanelSettings/PS_Menu.asset` | Scale With Screen Size, reference 1920×1080, theme `Default.tss` |
| `UI/Crafting/CraftingScreen.uxml` + `CraftingScreen.uss` | layout, bindings, styles on tokens |
| `Scripts/UI/Crafting/CraftingViewModel.cs` | plain C#, bindable, `IDisposable`; the only UI type that talks to the Sim |
| `Scripts/UI/Crafting/CraftingScreen.cs` | `MonoBehaviour` host: the only code that queries elements |
| `Scripts/UI/Common/PanelHost.cs` | `IPanelHost` over `UIDocument` (6000.3): the one file a `PanelRenderer` move edits |
| `Tests/EditMode/Crafting/CraftingScreenTests.cs` | UI Test Framework, EditMode |

## 2. Theme tokens

```css
/* UI/Theme/Tokens.uss — imported by every .tss; screen USS reads var(--…) only */
:root {
    --color-surface: #1E2330;
    --color-surface-raised: #2A3142;
    --color-text: #F2F4F8;            /* 14.3:1 on surface */
    --color-text-disabled: #A3AAB7;   /* 5.6:1 on surface-raised */
    --color-accent: #3FA7FF;
    --color-on-accent: #0B0E14;       /* 7.5:1 on accent */
    --space-2: 8px;
    --space-4: 16px;
    --font-size-body: 26px;           /* at the 1080p reference: XAG console floor, above PC 18 px */
    --focus-width: 3px;
}
/* UI/Theme/Default.tss — the theme of PS_HUD, PS_Menu and PS_World */
@import url("unity-theme://default");
@import url("Tokens.uss");
/* UI/Theme/HighContrast.tss — the same two imports, then Tokens_HighContrast.uss (pairs ≥ 7:1) */
```

Switching theme is one assignment, `panelSettings.themeStyleSheet = highContrast`, and re-themes every
screen; that swap is the theme's acceptance test. Required modes:
[standards/accessibility.md](standards/accessibility.md).

## 3. Layout, bindings, styles

```xml
<!-- UI/Crafting/CraftingScreen.uxml -->
<ui:UXML xmlns:ui="UnityEngine.UIElements">
    <Style src="CraftingScreen.uss" />
    <ui:VisualElement name="crafting-screen" class="screen">
        <ui:Label name="title" text="Crafting" class="title" />
        <ui:ListView name="recipe-list" class="recipe-list" virtualization-method="FixedHeight"
                     fixed-item-height="56" selection-type="Single" />
        <ui:Label name="selected-recipe">
            <Bindings>
                <ui:DataBinding property="text" data-source-path="SelectedName" binding-mode="ToTarget" />
            </Bindings>
        </ui:Label>
        <ui:Button name="craft-button" text="Craft" class="craft-button">
            <Bindings>
                <ui:DataBinding property="enabledSelf" data-source-path="CanCraftSelected"
                                binding-mode="ToTarget" />
            </Bindings>
        </ui:Button>
        <ui:Label name="result">
            <Bindings>
                <ui:DataBinding property="text" data-source-path="ResultText" binding-mode="ToTarget" />
            </Bindings>
        </ui:Label>
    </ui:VisualElement>
</ui:UXML>
```

```css
/* UI/Crafting/CraftingScreen.uss — tokens only: no literal colour, size or spacing */
.screen { flex-grow: 1; padding: var(--space-4); background-color: var(--color-surface); }
.screen Label { color: var(--color-text); font-size: var(--font-size-body); }
.recipe-list { flex-grow: 1; margin-bottom: var(--space-4); }
.recipe-list Label { padding: var(--space-2); }
.craft-button { background-color: var(--color-accent); color: var(--color-on-accent);
    transition-property: scale; transition-duration: 0.1s; }
.craft-button:hover { scale: 1.05 1.05; }
.craft-button:active { scale: 0.95 0.95; }
.craft-button:focus { border-width: var(--focus-width); border-color: var(--color-text); }
.craft-button:disabled { background-color: var(--color-surface-raised); color: var(--color-text-disabled); }
```

- Every binding states `binding-mode`: displays are `ToTarget`, `TwoWay` is only for input controls, and no
  binding uses `EveryUpdate` — each value changes through a notification.
- List rows are recycled `Label`s filled in `bindItem` from the item alone; hover and press animate `scale`
  only (no layout pass), and focus stays visible for gamepad and keyboard.
- `enabledSelf` as a binding target and the fixture's `rootVisualElement` (§6) are unverified against the
  kit research; `panelSize` and `simulate.*` are documented UI Test Framework members.
<!-- IF:unity.localization -->
- `text="Crafting"` and `text="Craft"` are layout placeholders: shipped UXML binds them to String Table
  entries, and row names come from the Defs' `LocalizedString`
  ([standards/localization.md](standards/localization.md)).
<!-- /IF -->

## 4. ViewModel — plain C#, no `VisualElement`

```csharp
// Scripts/UI/Crafting/CraftingViewModel.cs — {{ROOT_NAMESPACE}}.UI.Crafting
public readonly struct RecipeRow                                     // list item: static data, no binding
{
    public RecipeRow(RecipeData recipe, string displayName) { Recipe = recipe; DisplayName = displayName; }
    public RecipeData Recipe { get; }
    public string DisplayName { get; }
}

[GeneratePropertyBag]                                                 // compile-time property bag
public sealed class CraftingViewModel : INotifyBindablePropertyChanged, IDisposable
{
    private static readonly BindingId s_selectedName = nameof(SelectedName);   // cached: no per-notify parse
    private static readonly BindingId s_canCraftSelected = nameof(CanCraftSelected);
    private static readonly BindingId s_resultText = nameof(ResultText);
    private readonly ICraftingCommands _commands;
    private readonly ICraftingEvents _events;
    private readonly IReadOnlyInventory _inventory;
    private readonly List<RecipeRow> _rows;                           // fixed at boot, one per recipe
    private int _selected = -1;
    private string _resultText = string.Empty;

    public CraftingViewModel(ICraftingCommands commands, ICraftingEvents events, IReadOnlyInventory inventory,
        List<RecipeRow> rows)
    {
        _commands = commands; _events = events; _inventory = inventory; _rows = rows;
        _events.Crafted += OnCrafted;
        _inventory.Changed += OnInventoryChanged;
    }

    public event EventHandler<BindablePropertyChangedEventArgs> propertyChanged;
    public IList Rows => _rows;                                       // ListView.itemsSource
    public RecipeRow RowAt(int index) => _rows[index];
    [CreateProperty] public string SelectedName =>
        _selected < 0 ? string.Empty : _rows[_selected].DisplayName;
    [CreateProperty] public bool CanCraftSelected =>                  // the Sim's rule, never a local compare
        _selected >= 0 && CraftingSystem.CanCraft(_rows[_selected].Recipe, _inventory);
    [CreateProperty] public string ResultText => _resultText;

    public void Select(IEnumerable<int> indices)                      // ListView.selectedIndicesChanged
    {
        _selected = -1;
        foreach (int index in indices) { _selected = index; break; }
        Notify(s_selectedName);
        Notify(s_canCraftSelected);
    }
    public void CraftSelected()                                        // Button.clicked: an intent only
    {
        if (_selected >= 0) _commands.RequestCraft(_rows[_selected].Recipe.Id);
    }

    public void Dispose()
    {
        _events.Crafted -= OnCrafted;
        _inventory.Changed -= OnInventoryChanged;
    }
    private void OnInventoryChanged(InventoryChanged e) => Notify(s_canCraftSelected);

    private void OnCrafted(ItemCrafted e)       // the only writer of ResultText: nothing shows before the Sim
    {
        _resultText = "+" + e.Count;                                   // allocates per craft, never per frame
        Notify(s_resultText);
    }
    private void Notify(in BindingId id) =>
        propertyChanged?.Invoke(this, new BindablePropertyChangedEventArgs(id));
}
```

## 5. Host and panel seam

```csharp
// Scripts/UI/Common/PanelHost.cs — {{ROOT_NAMESPACE}}.UI.Common
public interface IPanelHost
{
    VisualElement Root { get; }                                        // null while no tree exists
    event Action<VisualElement> RootRebuilt;                           // after every (re)build
}

[RequireComponent(typeof(UIDocument))]
public sealed class PanelHost : MonoBehaviour, IPanelHost             // 6.5+: wraps PanelRenderer instead
{
    [SerializeField] private UIDocument _document;
    public VisualElement Root { get; private set; }
    public event Action<VisualElement> RootRebuilt;

    private void OnEnable()                                         // UIDocument rebuilds its tree on enable
    {
        Root = _document.rootVisualElement;
        RootRebuilt?.Invoke(Root);
    }
    private void OnDisable() => Root = null;
}

// Scripts/UI/Crafting/CraftingScreen.cs — thin host: queries, dataSource, clicked; no rules
public sealed class CraftingScreen : MonoBehaviour
{
    private const string k_RecipeList = "recipe-list";
    private const string k_CraftButton = "craft-button";
    [SerializeField] private PanelHost _panel;
    private CraftingViewModel _viewModel;
    private VisualElement _root;
    public void Initialize(ICraftingCommands commands, ICraftingEvents events, IReadOnlyInventory inventory,
        List<RecipeRow> rows)                                           // rows: Defs → RecipeData + name
    {
        _viewModel = new CraftingViewModel(commands, events, inventory, rows);
        _panel.RootRebuilt += OnRootRebuilt;
        if (_panel.Root != null) OnRootRebuilt(_panel.Root);
    }

    private void OnDestroy()
    {
        if (_viewModel == null) return;
        _panel.RootRebuilt -= OnRootRebuilt;
        if (_root != null) Unbind(_root, _viewModel);
        _viewModel.Dispose();
    }
    private void OnRootRebuilt(VisualElement root)
    {
        if (_root != null) Unbind(_root, _viewModel);
        _root = root;
        Bind(root, _viewModel);
    }

    internal static void Bind(VisualElement root, CraftingViewModel viewModel)
    {
        root.dataSource = viewModel;
        var list = root.Q<ListView>(k_RecipeList);
        list.makeItem = () => new Label();
        list.bindItem = (item, index) => ((Label)item).text = viewModel.RowAt(index).DisplayName;
        list.itemsSource = viewModel.Rows;
        list.selectedIndicesChanged += viewModel.Select;
        root.Q<Button>(k_CraftButton).clicked += viewModel.CraftSelected;
        root.schedule.Execute(() => list.Focus());                     // first focus, once, after layout
    }
    internal static void Unbind(VisualElement root, CraftingViewModel viewModel)
    {
        root.Q<ListView>(k_RecipeList).selectedIndicesChanged -= viewModel.Select;
        root.Q<Button>(k_CraftButton).clicked -= viewModel.CraftSelected;
        root.dataSource = null;
    }
}
```

- `Bind`/`Unbind` are `internal static` so the test drives the real wiring (the UI assembly declares
  `[assembly: InternalsVisibleTo("{{ROOT_NAMESPACE}}.Tests.EditMode")]`).
- Unity 6.5+: `PanelHost` wraps `PanelRenderer` and raises `RootRebuilt` from `RegisterUIReloadCallback`
  (`UIDocument` is deprecated in 6.6); no screen changes.

## 6. Test — UI Test Framework

```csharp
// Tests/EditMode/Crafting/CraftingScreenTests.cs — asmdef references Unity.UI.TestFramework.Runtime + .Editor
// Asserts ViewModel state and bound element values, never pixels (development/testing.md).
public sealed class CraftingScreenTests : UITestFixture
{
    private const string k_Screen = "Assets/_Project/UI/Crafting/CraftingScreen.uxml";

    [Test]
    public void Craft_AfterInputArrives_SendsIntentAndShowsOnlyTheSimResult()
    {
        var commands = new FakeCraftingCommands();                     // fakes live in the test assembly
        var events = new FakeCraftingEvents();
        var inventory = new FakeInventory { ["log"] = 0 };
        var recipe = new RecipeData("plank", "log", 1, "plank", 2, 0f);
        var viewModel = new CraftingViewModel(commands, events, inventory,
            new List<RecipeRow> { new RecipeRow(recipe, "Plank") });
        panelSize = new Vector2(1920, 1080);                            // PS_Menu reference resolution
        AssetDatabase.LoadAssetAtPath<VisualTreeAsset>(k_Screen).CloneTree(rootVisualElement);
        CraftingScreen.Bind(rootVisualElement, viewModel);
        rootVisualElement.Q<ListView>("recipe-list").selectedIndex = 0;
        simulate.FrameUpdate();                                         // layout + bindings
        Button craft = rootVisualElement.Q<Button>("craft-button");

        simulate.Click(craft);                                          // no log yet: disabled, no intent
        Assert.That(craft.enabledSelf, Is.False);
        Assert.That(commands.Requested, Is.Empty);
        inventory.Set("log", 1);                                        // raises Changed
        simulate.FrameUpdate();
        simulate.Click(craft);
        Assert.That(commands.Requested, Is.EqualTo(new[] { "plank" }));
        Assert.That(viewModel.ResultText, Is.Empty);                    // nothing predicted
        events.RaiseCrafted(new ItemCrafted(1, 0, "plank", 2));
        simulate.FrameUpdate();
        Assert.That(rootVisualElement.Q<Label>("result").text, Is.EqualTo("+2"));
    }
}
```

## Anti-patterns

- `.text =` in `Update()` or a `schedule.Execute(…).Every(` loop — bind a `[CreateProperty]` value.
- `Q<` or `Query<` in a ViewModel — only `CraftingScreen` queries, by `k_` element names.
- `<ui:DataBinding` without `binding-mode`, or `update-trigger="EveryUpdate"` on a notified value.
- `new ScrollView(` filled from `Rows` — `ListView` with `FixedHeight` and `fixed-item-height`.
- A hex colour or `px` size in `CraftingScreen.uss` — `var(--…)` from `Tokens.uss`.
- `[CreateProperty]` on a field, or a data source without `INotifyBindablePropertyChanged`.
- `clicked +=` or `selectedIndicesChanged +=` without the matching `-=` in `Unbind`.

## Sources

- Unity Manual 6.3 — Runtime data binding: https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-runtime-binding.html
- Unity Manual 6.3 — Define a data source: https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-runtime-binding-define-data-source.html
- Unity Manual 6.3 — Binding mode and update trigger: https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-runtime-binding-mode-update.html
- Unity Manual 6.3 — ListView: https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-uxml-element-ListView.html
- Unity Manual 6.3 — USS transitions: https://docs.unity3d.com/6000.3/Documentation/Manual/UIE-Transitions.html
- Unity Scripting API 6.6 — PanelRenderer: https://docs.unity3d.com/6000.6/Documentation/ScriptReference/UIElements.PanelRenderer.html
- UI Test Framework 6.3: https://docs.unity3d.com/Packages/com.unity.ui.test-framework@6.3/manual/index.html

See also: [standards/ui.md](standards/ui.md) · [standards/accessibility.md](standards/accessibility.md) ·
[standards/input.md](standards/input.md) · [examples/feature-example.md](examples/feature-example.md) ·
[development/testing.md](development/testing.md)
