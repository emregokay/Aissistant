# ScriptableObject data

Content is data: items, archetypes, world events and tuning values are ScriptableObject (SO) assets, so new
content ships as assets, not code. This doc owns SO definition types, naming, immutability, validation and the
hand-off to the Sim; event channels belong to
[standards/events-and-messaging.md](standards/events-and-messaging.md), save data to
[standards/save-system.md](standards/save-system.md).

## What an SO may hold

| Kind | Class suffix | Asset example | Rule |
|---|---|---|---|
| Catalog entry (item, archetype, world event, recipe) | `Def` | `IronSword_ItemDef` | immutable |
| Tuning / balance values | `Config` | `Hard_DifficultyConfig` | immutable |
| All Defs of one type | `Catalog` | `Base_ItemCatalog` | immutable |
| Registry of live objects | `RuntimeSet` | `Active_EnemyRuntimeSet` | `[NonSerialized]` list only |
| Event channel | `EventChannel` | `LevelCompleted_VoidEventChannel` | [standards/events-and-messaging.md](standards/events-and-messaging.md) |
| Runtime gameplay state (health, stock, progress), save data, services | — | — | never: Sim state, save system, composition root |

- Adding content of an existing kind is a new asset; if it needs a code change, the Def is missing a field.
- Assets live in the Data folder tree of [architecture/folder-structure.md](architecture/folder-structure.md);
  many objects sharing one Def is the flyweight pattern of
  [architecture/game-architecture.md](architecture/game-architecture.md).

## Naming and identity

- Asset name = `<Content>_<ClassName>` in PascalCase ASCII: `IronSword_ItemDef`, `Merchant_ArchetypeDef`,
  `Storm_WorldEventDef`, `Hard_DifficultyConfig`.
- Every concrete SO type carries `[CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Data/<ClassName>")]`.
- Every Def has a stable `id`: lowercase ASCII `[a-z0-9_]+`, unique within its catalog. Renaming the asset
  file is safe; changing an `id` after release is a save migration
  ([standards/save-system.md](standards/save-system.md)).

HARD RULE: saves and network messages reference content by `id` — never by asset name, path or instance ID.

## Definition contract

```csharp
[CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Data/ItemDef")]
public sealed class ItemDef : ScriptableObject, IValidatable
{
    [SerializeField] private string _id;
    [SerializeField, Min(0)] private int _price;
    [SerializeField, Min(1)] private int _maxStack = 1;
    [SerializeField] private Sprite _icon;                      // presentation: read by the View only

    public string Id => _id;
    public Sprite Icon => _icon;
    public ItemData ToData() => new ItemData(_id, _price, _maxStack);   // gameplay values only

    public void Validate(List<string> errors)
    {
        if (string.IsNullOrEmpty(_id)) { errors.Add($"{name}: empty id"); }
        if (_maxStack < 1) { errors.Add($"{name}: maxStack < 1"); }
    }

    private void OnValidate()                                   // Editor-only callback
    {
        var errors = new List<string>();
        Validate(errors);
        foreach (string error in errors) { Debug.LogError(error, this); }
    }
}

// Engine-free assembly the Sim references (graph: standards/assemblies.md)
public sealed class ItemData
{
    public ItemData(string id, int price, int maxStack) { Id = id; Price = price; MaxStack = maxStack; }
    public string Id { get; }
    public int Price { get; }
    public int MaxStack { get; }
}
```

## Immutability

HARD RULE: player code never writes a serialized SO field at runtime — in the Editor the write persists into
the asset, in a player it is lost when the asset unloads; runtime values are copied into Sim objects at load.

- Fields follow the `[SerializeField] private` rule of [standards/csharp-style.md](standards/csharp-style.md)
  and are read through get-only properties; collections are exposed as `IReadOnlyList<T>`; no public setters.
- Defs hold data, validation and the `ToData()` conversion only — gameplay rules live in the Sim.
- Tuning values (damage, prices, timings, spawn rates) live in `Def`/`Config` fields, never as literals in Sim
  or View code.
- SOs never reference scene objects (an asset cannot keep them); mutable SO "variables" (`FloatVariable`,
  `IntReference`) holding gameplay state are forbidden.
- Serialized collections are arrays or `List<T>` of `[Serializable]` structs. `Dictionary<,>` fields are not
  serialized on 6.3 (6.6 adds it; rely on it only when the minimum editor is 6.6) — lookups are built in
  `Build()`.
- Player code never calls `ScriptableObject.CreateInstance` or `Instantiate(` on an SO; `new` on an SO type is
  always a defect (UNT0011). Tests and Editor tooling may create instances.
- SO `Awake`/`OnEnable` never initialise runtime caches: with domain reload off
  ([standards/project-settings.md](standards/project-settings.md)) an asset stays loaded across Play sessions
  and those callbacks are not guaranteed to rerun — the composition root calls `Build()` instead.

## Hand-off to the Sim

HARD RULE: Sim assemblies never reference a ScriptableObject type — they receive plain C# data (`ItemData`) or
interfaces declared on the Sim side; the allowed assembly graph is in
[standards/assemblies.md](standards/assemblies.md).

- The composition root ([architecture/dependency-injection.md](architecture/dependency-injection.md)) builds
  every catalog once at boot: `ItemCatalog.Build()` returns `IReadOnlyDictionary<string, ItemData>` and throws
  `InvalidOperationException` naming both assets on an empty or duplicate `id`.
- `ToData()` copies gameplay values only; presentation fields (icon, prefab, display name, audio) are read by
  the View from the Def. A Def-to-Def reference becomes the target's `id` in the Sim data.
- Per-instance state (stack count, durability) is a Sim class (`ItemState`) pointing at the shared `ItemData`.
<!-- IF:unity.addressables -->
- Defs point at prefabs, audio clips and large textures through `AssetReference` fields, so loading a catalog
  loads no content ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->
<!-- IF:unity.localization -->
- Player-facing text on a Def is a `LocalizedString`, never a literal `string`
  ([standards/localization.md](standards/localization.md)).
<!-- /IF -->

## Validation

- Every Def and Config implements `IValidatable { void Validate(List<string> errors); }`; `OnValidate` calls
  it and logs each error with the asset as context (`Debug.LogError(message, this)`).
- `OnValidate` has no side effects: it never creates, destroys or renames assets and never calls
  `AssetDatabase` or `SendMessage`.
- `DataValidationTests` (Edit Mode) loads every SO under `Assets/_Project`
  (`AssetDatabase.FindAssets("t:ScriptableObject", new[] { "Assets/_Project" })`), runs `Validate` on each
  `IValidatable` and checks `id` uniqueness per catalog ([development/testing.md](development/testing.md)).

HARD RULE: an asset that fails `Validate()` fails CI — an Inspector error alone is not a gate.

## Runtime sets

```csharp
public abstract class RuntimeSet<T> : ScriptableObject
{
    [NonSerialized] private readonly List<T> _items = new();
    public IReadOnlyList<T> Items => _items;
    public void Add(T item) => _items.Add(item);
    public bool Remove(T item) => _items.Remove(item);
}

[CreateAssetMenu(menuName = "{{ROOT_NAMESPACE}}/Data/EnemyRuntimeSet")]
public sealed class EnemyRuntimeSet : RuntimeSet<EnemyView> { }   // concrete: SO assets cannot be generic
```

- Members add themselves in `OnEnable` and remove themselves in `OnDisable`; a set replaces
  `FindObjectsByType` scans and static lists.
- Non-serialized registries — a runtime set's list and an event channel's listeners — are the only runtime
  data an SO may hold: read-only to consumers, never saved.
- In the Editor assets stay loaded across Play sessions, so a Play Mode test asserts `Items.Count == 0` after
  the owning scene unloads.

## Anti-patterns

- `public` fields or public setters on a `ScriptableObject` subclass → `[SerializeField] private` + get-only
  property.
- A runtime assignment to a Def/Config field (`_def.Price = `) → copy the value into Sim state.
- `ScriptableObject.CreateInstance<`, `Instantiate(` of an SO or `new ItemDef(` in player code (UNT0011).
- `using UnityEngine;` added to a Sim file to read a Def → pass `ItemData`.
- A literal tuning number in Sim or View (`damage * 1.25f`) → `Config` field.
- `Resources.Load<` or `FindObjectsByType` to find Defs or set members → catalog reference or runtime set (ban
  list: [standards/unity-patterns.md](standards/unity-patterns.md)).
- `[SerializeField] private Dictionary<` on 6.3 → serializable array + `Build()` lookup.
- A save field holding `def.name` or `GetInstanceID()` → `def.Id`.
- `OnValidate` calling `AssetDatabase.`, `CreateAsset(` or `SendMessage(` → pure checks.
- `FloatVariable`-style SO holding health or score → Sim state.
- A runtime set list without `[NonSerialized]` → non-serialized list + leak assertion.

## Sources

- Unity — Architect game code with ScriptableObjects (how-to, e-book 2023) — https://unity.com/how-to/architect-game-code-scriptable-objects
- Ryan Hipple — Game Architecture with Scriptable Objects, Unite Austin 2017 — https://www.youtube.com/watch?v=raQ3iHhE_Kk
- Unity — Level up your code with game programming patterns (flyweight) — https://unity.com/resources/level-up-your-code-with-game-programming-patterns
- Unity Manual — Domain reloading (6000.3) — https://docs.unity3d.com/6000.3/Documentation/Manual/domain-reloading.html
- Unity Manual — New in Unity 6.6 (Dictionary serialization) — https://docs.unity3d.com/6000.6/Documentation/Manual/WhatsNewUnity66.html
- Unity Manual — Assembly Definition properties (No Engine References) — https://docs.unity3d.com/6000.3/Documentation/Manual/class-AssemblyDefinitionImporter.html
- Microsoft.Unity.Analyzers rule index (UNT0011) — https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md

See also: [standards/events-and-messaging.md](standards/events-and-messaging.md) ·
[standards/save-system.md](standards/save-system.md) ·
[architecture/game-architecture.md](architecture/game-architecture.md) ·
[standards/assemblies.md](standards/assemblies.md) ·
[examples/feature-example.md](examples/feature-example.md)
