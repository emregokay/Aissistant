# Feature example — one slice through every layer

Reference implementation of one gameplay feature — crafting at a workbench — from ScriptableObject Def to
Sim rules, UI (`{{UI_SYSTEM}}`), the multiplayer seam and EditMode tests. Rules live in the linked owner
docs; the definition of done is [development/feature-checklist.md](development/feature-checklist.md). When
the kit is applied, the agent may swap crafting for one real feature of {{PROJECT_NAME}}; the shape stays.

## 1. The slice

| Layer | File under `Assets/_Project/` | Types | References |
|---|---|---|---|
| Data | `Scripts/Data/Crafting/RecipeDef.cs`; asset `Data/Recipes/Plank_RecipeDef.asset` | `RecipeDef` | Sim |
| Sim | `Scripts/Sim/Crafting/CraftingSystem.cs` | `RecipeData`, `ItemCrafted`, seams, `CraftingSystem` | no project assembly, no `UnityEngine` |
| Core | `Scripts/Core/Crafting/LocalCraftingCommands.cs` | single-player forwarder | Sim |
| UI | `Scripts/UI/Crafting/` | Presenter + View (uGUI) or ViewModel + Screen (UI Toolkit) | Sim, Core |
| Tests | `Tests/EditMode/Crafting/` | `CraftingSystemTests`, `CraftingPresenterTests` | the layers above |

Flow: Craft button → View event → Presenter or ViewModel → `ICraftingCommands.RequestCraft(recipeId)` →
forwarder or Net adapter → `CraftingSystem.Craft(actorId, recipeId)` → `ItemCrafted` → Presenter → View.

## 2. Data — the Def

Snippets show the type only, except the Sim file: the namespace follows the folder (header comment) and
`using` lines are omitted.

```csharp
// Scripts/Data/Crafting/RecipeDef.cs — {{ROOT_NAMESPACE}}.Data.Crafting (assembly references Sim)
[CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Data/RecipeDef")]
public sealed class RecipeDef : ScriptableObject, IValidatable
{
    [SerializeField] private string _id;                            // "plank": [a-z0-9_]+, frozen at release
    [SerializeField] private ItemDef _input;
    [SerializeField, Min(1)] private int _inputCount = 1;
    [SerializeField] private ItemDef _output;
    [SerializeField, Min(1)] private int _outputCount = 1;
    [SerializeField, Range(0f, 1f)] private float _bonusChance;       // chance of one extra output
    [SerializeField] private Sprite _icon;                            // presentation: read by the UI only

    public string Id => _id;
    public RecipeData ToData() =>                                      // gameplay values; Def refs → ids
        new RecipeData(_id, _input.Id, _inputCount, _output.Id, _outputCount, _bonusChance);

    public void Validate(List<string> errors)                          // OnValidate logs these in the Editor
    {
        if (string.IsNullOrEmpty(_id)) errors.Add($"{name}: empty id");
        if (_input == null || _output == null) errors.Add($"{name}: input or output ItemDef missing");
    }
}
```

Boot builds the catalog once — `RecipeCatalog.Build(defs)` returns `IReadOnlyDictionary<string, RecipeData>`
and throws on an empty or duplicate id — and `DataValidationTests` runs `Validate` on every Def in CI
([standards/scriptable-object-data.md](standards/scriptable-object-data.md)); a new recipe is an asset.

## 3. Sim — rules, payload, seams

```csharp
// Scripts/Sim/Crafting/CraftingSystem.cs — assembly {{ROOT_NAMESPACE}}.Sim, "noEngineReferences": true
using System;
using System.Collections.Generic;

namespace {{ROOT_NAMESPACE}}.Sim.Crafting
{
    public readonly struct RecipeData                                  // one catalog entry, from RecipeDef
    {
        public readonly string Id, InputId, OutputId;
        public readonly int InputCount, OutputCount;
        public readonly float BonusChance;
        public RecipeData(string id, string inputId, int inputCount, string outputId, int outputCount,
            float bonusChance)
        {
            Id = id; InputId = inputId; InputCount = inputCount;
            OutputId = outputId; OutputCount = outputCount; BonusChance = bonusChance;
        }
    }

    public readonly struct ItemCrafted                                 // data only, stamped with the Sim tick
    {
        public readonly int Tick, ActorId, Count;
        public readonly string RecipeId;
        public ItemCrafted(int tick, int actorId, string recipeId, int count)
        { Tick = tick; ActorId = actorId; RecipeId = recipeId; Count = count; }
    }

    public interface ICraftingCommands { void RequestCraft(string recipeId); }   // what the UI may ask
    public interface ICraftingEvents { event Action<ItemCrafted> Crafted; }      // what the UI hears

    public sealed class CraftingSystem : ICraftingEvents               // owned and ticked by GameSession
    {
        public const string k_NoActor = "CRAFT_NO_ACTOR";
        public const string k_UnknownRecipe = "CRAFT_UNKNOWN_RECIPE";
        public const string k_MissingInput = "CRAFT_MISSING_INPUT";
        private readonly IReadOnlyDictionary<string, RecipeData> _recipes;
        private readonly IReadOnlyDictionary<int, Inventory> _inventories;  // per actor, owned by GameSession
        private readonly IRandom _random;                                    // this system's own stream
        private int _tick;
        public CraftingSystem(IReadOnlyDictionary<string, RecipeData> recipes,
            IReadOnlyDictionary<int, Inventory> inventories, IRandom random)
        {
            _recipes = recipes; _inventories = inventories; _random = random;
        }
        public event Action<ItemCrafted> Crafted;

        public static bool CanCraft(in RecipeData recipe, IReadOnlyInventory inventory) =>  // Sim + UI hint
            inventory.CountOf(recipe.InputId) >= recipe.InputCount;

        public IntentResult Craft(int actorId, string recipeId)           // authority API: every rule is here
        {
            if (!_inventories.TryGetValue(actorId, out Inventory inventory)) return Reject(k_NoActor);
            if (!_recipes.TryGetValue(recipeId, out RecipeData recipe)) return Reject(k_UnknownRecipe);
            if (!CanCraft(recipe, inventory)) return Reject(k_MissingInput);

            inventory.Remove(recipe.InputId, recipe.InputCount);
            int count = recipe.OutputCount + (_random.NextFloat() < recipe.BonusChance ? 1 : 0);
            inventory.Add(recipe.OutputId, count);
            Crafted?.Invoke(new ItemCrafted(_tick, actorId, recipeId, count));
            return new IntentResult(true, null);
        }

        public void Tick(float dt) => _tick++;                          // GameSession.Tick → each system once
        private static IntentResult Reject(string code) => new IntentResult(false, code);  // nothing changed
    }
}
```

- Not shown: `Inventory` (implements `IReadOnlyInventory`: `CountOf`, `Changed` with `InventoryChanged`) and
  `IntentResult` (`Accepted`, `RejectCode`). `GameSession` gives the system its own seeded `IRandom` stream
  and forwards `Tick` ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- The UI never re-implements `CanCraft`: the button state and the authority call the same Sim function.

## 4. Core — single-player forwarder

```csharp
// Scripts/Core/Crafting/LocalCraftingCommands.cs — {{ROOT_NAMESPACE}}.Core.Crafting
public sealed class LocalCraftingCommands : ICraftingCommands         // single-player: the local actor
{
    private readonly CraftingSystem _crafting;
    private readonly int _localActorId;
    public LocalCraftingCommands(CraftingSystem crafting, int localActorId)
    { _crafting = crafting; _localActorId = localActorId; }
    public void RequestCraft(string recipeId)
    {
        IntentResult result = _crafting.Craft(_localActorId, recipeId);
        if (!result.Accepted) Debug.LogWarning($"CRAFT_REJECTED {result.RejectCode} recipe={recipeId}");
    }
}
```

The composition root binds `ICraftingCommands` to this forwarder; the UI scene root passes the screen the
seams, `IReadOnlyInventory` and the recipe through `Initialize(...)`, never `GameServices`
([architecture/dependency-injection.md](architecture/dependency-injection.md)).

## 5. UI — {{UI_SYSTEM}}

<!-- IF:unity.ui in (ugui, mixed) -->
uGUI uses MVP: a plain C# presenter and a humble view behind `ICraftingView`
([standards/ui.md](standards/ui.md)).

```csharp
// Scripts/UI/Crafting/CraftingPresenter.cs — {{ROOT_NAMESPACE}}.UI.Crafting; plain C#, no Unity objects
public interface ICraftingView
{
    event Action CraftClicked;
    void ShowCanCraft(bool canCraft);
    void ShowCrafted(int count);
}

public sealed class CraftingPresenter : IDisposable
{
    private readonly ICraftingView _view;
    private readonly ICraftingCommands _commands;
    private readonly ICraftingEvents _events;
    private readonly IReadOnlyInventory _inventory;
    private readonly RecipeData _recipe;                                // this workbench's recipe
    public CraftingPresenter(ICraftingView view, ICraftingCommands commands, ICraftingEvents events,
        IReadOnlyInventory inventory, RecipeData recipe)
    {
        _view = view; _commands = commands; _events = events; _inventory = inventory; _recipe = recipe;
        _view.CraftClicked += OnCraftClicked;
        _events.Crafted += OnCrafted;
        _inventory.Changed += OnInventoryChanged;
        Refresh();                                                      // current state once, then events
    }
    public void Dispose()
    {
        _view.CraftClicked -= OnCraftClicked;
        _events.Crafted -= OnCrafted;
        _inventory.Changed -= OnInventoryChanged;
    }
    private void OnCraftClicked() => _commands.RequestCraft(_recipe.Id);       // an intent, never a rule
    private void OnInventoryChanged(InventoryChanged e) => Refresh();
    private void Refresh() => _view.ShowCanCraft(CraftingSystem.CanCraft(_recipe, _inventory));
    private void OnCrafted(ItemCrafted e) { if (e.RecipeId == _recipe.Id) _view.ShowCrafted(e.Count); }
}

// Scripts/UI/Crafting/CraftingView.cs — humble view: widgets and visuals, no rules
public sealed class CraftingView : MonoBehaviour, ICraftingView
{
    [SerializeField] private Button _craftButton;
    [SerializeField] private TMP_Text _result;
    private CraftingPresenter _presenter;
    public event Action CraftClicked;

    public void Initialize(ICraftingCommands commands, ICraftingEvents events,
        IReadOnlyInventory inventory, RecipeData recipe) =>
        _presenter = new CraftingPresenter(this, commands, events, inventory, recipe);

    public void ShowCanCraft(bool canCraft) => _craftButton.interactable = canCraft;
    public void ShowCrafted(int count) => _result.SetText("+{0}", count);     // no string allocation
    private void OnEnable() => _craftButton.onClick.AddListener(OnCraftButton);
    private void OnDisable() => _craftButton.onClick.RemoveListener(OnCraftButton);
    private void OnDestroy() => _presenter?.Dispose();                       // plain C# object: ?. is safe
    private void OnCraftButton() => CraftClicked?.Invoke();
}
```
<!-- /IF -->
<!-- IF:unity.ui in (uitk, mixed) -->
UI Toolkit uses MVVM: the `CraftingScreen` host receives the same seams in `Initialize(...)` and creates a
`CraftingViewModel` whose `[CreateProperty]` values are bound in UXML; the full screen with theme tokens,
host and UI Test Framework test is [examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md).
<!-- /IF -->

<!-- IF:unity.multiplayer -->
## 6. Multiplayer seam

- On a client the Net adapter implements `ICraftingCommands` (an RPC carrying `recipeId` only; the server
  calls `Craft` with the actor of the sender connection) and `ICraftingEvents` (raised from an event RPC);
  `IReadOnlyInventory` is a mirror of the replicated inventory. The server keeps the Sim bindings.
- Presenter, View and ViewModel code is identical offline and online; only the composition binds other
  implementations ([architecture/netcode-architecture.md](architecture/netcode-architecture.md) §2–3).
- Inventory counts are persistent state, so they replicate; `ItemCrafted` is a momentary effect, so it
  travels as an event RPC. Adapter, rejection feedback and late-join test:
  [examples/netcode-adapter.md](examples/netcode-adapter.md).
<!-- /IF -->

## 7. Tests — EditMode, no scene

```csharp
// Tests/EditMode/Crafting/CraftingSystemTests.cs — {{ROOT_NAMESPACE}}.Tests.EditMode.Crafting
public sealed class CraftingSystemTests
{
    private const int k_Actor = 1;
    private Inventory _inventory;

    [Test]
    public void Craft_WithInput_ConsumesInputAndRaisesCrafted()
    {
        CraftingSystem crafting = Create(logs: 1, bonusChance: 0f);
        var crafted = new List<ItemCrafted>();
        crafting.Crafted += crafted.Add;
        IntentResult result = crafting.Craft(k_Actor, "plank");
        Assert.That(result.Accepted, Is.True);
        Assert.That(_inventory.CountOf("log"), Is.EqualTo(0));
        Assert.That(_inventory.CountOf("plank"), Is.EqualTo(2));
        Assert.That(crafted.Count, Is.EqualTo(1));
    }

    [TestCase(0, "plank", CraftingSystem.k_MissingInput)]
    [TestCase(3, "unknown", CraftingSystem.k_UnknownRecipe)]
    public void Craft_InvalidIntent_RejectsAndChangesNothing(int logs, string recipeId, string code)
    {
        CraftingSystem crafting = Create(logs, bonusChance: 0f);
        Assert.That(crafting.Craft(k_Actor, recipeId).RejectCode, Is.EqualTo(code));
        Assert.That(_inventory.CountOf("log"), Is.EqualTo(logs));
        Assert.That(_inventory.CountOf("plank"), Is.EqualTo(0));
    }

    private CraftingSystem Create(int logs, float bonusChance, uint seed = 42)
    {
        _inventory = new Inventory();
        _inventory.Add("log", logs);
        var recipes = new Dictionary<string, RecipeData>
            { ["plank"] = new RecipeData("plank", "log", 1, "plank", 2, bonusChance) };
        var inventories = new Dictionary<int, Inventory> { [k_Actor] = _inventory };
        return new CraftingSystem(recipes, inventories, new SeededRandom(seed));
    }
}
```

- `Craft_SameSeed_ProducesSameBonusSequence`: two runs of 20 crafts with `bonusChance` 0.5 and seed 7 yield
  equal output counts — the injected `IRandom` makes every outcome replayable.
<!-- IF:unity.ui in (ugui, mixed) -->
- `CraftingPresenterTests` builds the presenter with fakes and one log in the inventory: a click sends
  exactly `RequestCraft("plank")`, and `ShowCrafted` runs only after a raised `ItemCrafted`.
<!-- /IF -->
- Naming, coverage gate and CI cadence: [development/testing.md](development/testing.md).

## Anti-patterns

- `CountOf(` compared in `*Presenter.cs`, `*ViewModel.cs` or `*View.cs` — call `CraftingSystem.CanCraft`.
- `using UnityEngine;` or a `…Def` type in `Scripts/Sim/` — the Sim receives `RecipeData`.
- `.Craft(` called from a View, Presenter or ViewModel — send `ICraftingCommands.RequestCraft`.
- `new System.Random(` or `UnityEngine.Random.` in Sim — the injected `IRandom` stream.
- `_result.text = $"` on a TMP label — `SetText("+{0}", count)`.
- `StartCoroutine(` or `WaitForSeconds` deciding when a craft completes — a Sim state counted in ticks.
- A reject path that changes state or goes unlogged — `IntentResult` with a `CRAFT_*` code, nothing changed.

## Sources

- Meszaros, xUnit Test Patterns — Humble Object: http://xunitpatterns.com/Humble%20Object.html
- Unity — Architect game code with ScriptableObjects: https://unity.com/how-to/architect-game-code-scriptable-objects
- Unity — Level up your code with game programming patterns: https://unity.com/resources/level-up-your-code-with-game-programming-patterns
- Unity Learn — Design Patterns (Unity 6), MVP: https://learn.unity.com/course/design-patterns-unity-6
- Unity Manual 6.3 — Edit Mode vs Play Mode tests: https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[standards/ui.md](standards/ui.md) · [development/testing.md](development/testing.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
