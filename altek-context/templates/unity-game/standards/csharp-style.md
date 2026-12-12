# C# style

Naming, file layout, the Inspector field contract, the C# 9 language level of Unity 6.x, `UnityEngine.Object`
null semantics and the analyzer/warning gate for every `.cs` file under `Assets/`. Unity API bans live in
[standards/unity-patterns.md](standards/unity-patterns.md), assembly layout in
[standards/assemblies.md](standards/assemblies.md), async rules in [standards/async.md](standards/async.md).

## Language level: C# 9.0

This project runs Unity `{{UNITY_VERSION}}`. Unity 6.3 LTS (6000.3) through 6.6 compile C# 9.0 (Roslyn) for
Mono and IL2CPP, with gaps:

| Construct | In Unity 6.3–6.6 | Write instead |
|---|---|---|
| `init` accessor; positional `record` (it generates `init`) | unsupported | constructor + get-only property |
| non-positional `record` class | compiles; Unity never serializes it | `[Serializable]` class/struct for anything serialized |
| covariant returns, `[ModuleInitializer]`, `[SkipLocalsInit]`, unmanaged function-pointer conventions | unsupported | plain override; explicit init from the composition root |
| file-scoped `namespace X;`, `global using` (C# 10) | does not compile | `namespace X { … }`, per-file `using` |
| `record struct`, `required`, primary constructors, collection expressions, raw strings, list patterns (C# 10–12) | does not compile | `readonly struct` + `IEquatable<T>`, constructor parameters, `new[] { … }`, `@"…"`, explicit checks |

HARD RULE: code compiles as C# 9.0 the way Unity ships it — no `-langversion` in `csc.rsp`, no
`IsExternalInit` polyfill, no `init` accessor.

- Use what C# 9 offers: target-typed `new()`, `switch` expressions, relational and logical patterns
  (`is > 0 and < 10`), `static` lambdas, `readonly struct`.
- Sim files start with `#nullable enable`. Files with `[SerializeField]` fields do not: Unity assigns those
  after construction, which nullable flow analysis cannot see.

## Naming

| Element | Convention | Example |
|---|---|---|
| Namespace | asmdef `rootNamespace` + folder path below the asmdef | `{{ROOT_NAMESPACE}}.Sim.Combat` |
| Type, method, property, event | PascalCase | `WaveSpawner`, `SpawnWave()` |
| Interface | `I` + capability | `IDamageable`, `ISaveStore` |
| Non-public instance field | `_camelCase` | `_currentHealth` |
| Static field (`static readonly` included) | `s_camelCase` | `s_openHash` |
| `const` (any access) | `k_PascalCase` | `k_MaxPlayers` |
| Public field (Sim `readonly struct` only) | PascalCase | `public readonly int Amount;` |
| Local, parameter | camelCase | `damageAmount` |
| Boolean field, property, parameter | `is`/`has`/`can` prefix | `_isAlive`, `CanJump` |
| Method | verb phrase; a `bool` method asks a question | `ApplyDamage()`, `IsGameOver()` |
| Method returning `Awaitable`/`Task`/`UniTask` | `Async` suffix | `LoadLevelAsync()` |
| Event | verb phrase: `-ing` before the fact, past tense after | `DoorOpening`, `DoorOpened` |
| Event handler | `On` + event; `On` + source + event when two sources share a name | `OnDoorOpened` |
| Enum | singular; `[Flags]` enums plural | `Direction`, `AttackModes` |
| Generic parameter | `T` or `T` + noun | `TItem` |

- Identifiers, file, folder and asset names are English ASCII. No abbreviations except loop counters
  `i`/`j`/`k` and `Id`/`Min`/`Max`; two-letter acronyms stay upper case (`UIRoot`), longer ones are
  Pascal (`HudPresenter`); no `m_` or Hungarian prefixes (`m_Speed`, `strName`).
- Raise events inline (`Opened?.Invoke()`); a dedicated raiser method is named `Raise<Event>`.
<!-- IF:unity.localization -->
- Player-facing text: no literals in code, per [standards/localization.md](standards/localization.md).
<!-- /IF -->
- Field names are part of a serialized format: a DTO bound to an external JSON schema keeps the schema's keys.

## Files and layout

- One top-level type per file; file name = type name (a MonoBehaviour or ScriptableObject script does not
  bind to its asset otherwise). No type lives in the global namespace.
- Member order: `const` → static fields → `[SerializeField]` fields → other instance fields → properties →
  events → Unity messages in execution order (`Awake`, `OnEnable`, `Start`, `FixedUpdate`, `Update`,
  `LateUpdate`, `OnDisable`, `OnDestroy`) → public methods → private methods → nested private types.
- `#region` is forbidden; a type that needs regions is split.
- Allman braces, 4-space indent, lines ≤ 120 characters; every `if`/`else`/`for`/`foreach`/`while` body has
  braces, one-liners included. The `.editorconfig` at the Unity project root is the only formatting source.
- Access modifiers are explicit. Classes are `sealed` unless built for inheritance; Unity messages are
  `private` unless a subclass extends them (`protected virtual`).
- `var` only when the type is visible on the right-hand side (`new`, cast). No magic numbers: a `k_`
  constant or a ScriptableObject config field
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).

```csharp
using System;
using UnityEngine;

namespace {{ROOT_NAMESPACE}}.View.Doors
{
    /// <summary>Plays the door animation; the open/closed state lives in Sim.</summary>
    [DisallowMultipleComponent]
    public sealed class DoorView : MonoBehaviour
    {
        private const float k_MinOpenSeconds = 0.1f;
        private static readonly int s_openHash = Animator.StringToHash("Open");

        [SerializeField, Tooltip("Animator with an 'Open' bool parameter")]
        private Animator _animator;

        [SerializeField, Min(k_MinOpenSeconds), Tooltip("Open animation length in seconds")]
        private float _openSeconds = 0.5f;

        public float OpenSeconds => _openSeconds;

        public event Action Opened;

        public void PlayOpen()
        {
            _animator.SetBool(s_openHash, true);
            Opened?.Invoke();
        }
    }
}
```

## Inspector fields

HARD RULE: no `public` field except `const` on a Unity-serialized type (MonoBehaviour, ScriptableObject,
`[Serializable]`); Inspector data is `[SerializeField] private`, exposed through a read-only property.

- Every serialized number carries `[Min]` or `[Range]` and a `[Tooltip]` naming its unit ("seconds", "m/s").
- `[field: SerializeField]` is forbidden: the YAML key becomes `<Name>k__BackingField` and renaming the
  property silently drops the data.

HARD RULE: renaming a serialized field adds `[FormerlySerializedAs("oldName")]` and keeps it until every
asset is re-saved; a type stored through `[SerializeReference]` gets `[MovedFrom]` when its namespace, class
or assembly changes.

## `UnityEngine.Object` null checks

Unity overloads `==` so a destroyed object equals `null` while the C# reference is still set; `?.`, `??`,
`??=`, `is null`, `is not null` and `ReferenceEquals` bypass that overload and touch a dead object.

HARD RULE: none of `?.`, `??`, `??=`, `is null`, `is not null` is applied to an operand typed
`UnityEngine.Object` or a subclass; write `x != null` / `x == null`, or use `TryGetComponent`.

- An interface-typed reference that may hold a component (`IDamageable target`) compares by reference, so
  `target != null` misses destroyed objects: check it with the Core helper `UnityObjects.IsAlive(object o)`
  (`o is UnityEngine.Object u ? u != null : o != null`).
- Plain C# types (Sim classes, DTOs, delegates) use `?.` and `??` freely.

## Errors, docs and comments

- Expected failures in Sim return `bool TryX(…, out T)` or a result struct with a reason enum; `throw` is
  reserved for violated preconditions (`ArgumentException`, `InvalidOperationException`).
- A `catch` rethrows, converts to a result, or logs with `Debug.LogException(e)` outside Sim; an empty
  `catch` is forbidden except `catch (OperationCanceledException)` in an outermost async handler
  ([standards/async.md](standards/async.md)).
- `/// <summary>` on every public type and member of Sim assemblies and on every interface: the contract,
  units and valid ranges. Comments say why, not what; no commented-out code; a `TODO` carries a tracker id
  (`// TODO(#412): …`).
- `#pragma warning disable <id>` names one ID, has a reason comment on the same line and is closed by
  `#pragma warning restore <id>`.

## Analyzers and the warning gate

| Item | Rule |
|---|---|
| Package | Microsoft.Unity.Analyzers 1.27.0 (Aug 2026; rules UNT0001–UNT0046): DLL in `Assets/Analyzers/`, asset label `RoslynAnalyzer` (case-sensitive), every platform unticked in the Plugin Inspector |
| IDE copies | the VS "Game development with Unity" workload, the VS Code Unity extension and the NuGet package for Rider report in the IDE only; the `Assets/` copy makes batchmode and CI compiles enforce the rules |
| Severity | `<Assembly>.ruleset` beside each `.asmdef` (Sim strictest) governs Unity's compile; the root `.editorconfig` mirrors it for IDEs |
| Errors (minimum) | UNT0001 empty Unity message · UNT0002 tag compare · UNT0007/0008/0023/0029 null operators on Unity objects · UNT0010/0011 `new` on MonoBehaviour/ScriptableObject · UNT0026 `GetComponent` + null check · UNT0028 allocating physics query · UNT0038 `WaitForSeconds` created per call · UNT0041 string Animator parameter · UNT0044 interpolated string into TMP text · UNT0046 uncached `Shader.PropertyToID` |
| Warnings | `Assets/csc.rsp` (project-wide; per-asmdef `.rsp` is unverified for 6.3) holds `-warnaserror+`; a `-nowarn:<id>` line needs a `#` reason line above it; `.rsp` edits apply on the next recompile |
| Built-in | enable the Serialization Rules analyzer (6.5+); treat Unity API Compatibility (UAC) warnings as errors (6.6) |

HARD RULE: the project compiles with zero warnings and zero analyzer errors; a suppression covers one ID and
states its reason in the ruleset, `csc.rsp` or `#pragma` line.

```ini
# .editorconfig at the Unity project root: IDE formatting + mirrored analyzer severities
root = true

[*.cs]
indent_style = space
indent_size = 4
csharp_new_line_before_open_brace = all
csharp_prefer_braces = true
dotnet_style_require_accessibility_modifiers = always
dotnet_diagnostic.UNT0008.severity = error
```

## Anti-patterns

- `namespace {{ROOT_NAMESPACE}}.Sim;` or `global using` — block namespace and per-file `using`.
- `{ get; init; }`, `record Hit(int Damage)` — constructor + get-only property.
- `public float speed;` on a MonoBehaviour — `[SerializeField] private float _speed;` + property.
- `[field: SerializeField]` — an explicit `[SerializeField] private` backing field.
- `m_Speed`, `strName`, `goPlayer` — `_speed`, `name`, `player`.
- `_target?.TakeDamage(5)` on a component, or `target != null` on an interface — `_target != null`;
  `UnityObjects.IsAlive(target)`.
- `#region`, `catch { }`, commented-out code — split the type; rethrow or log; delete.
- `-langversion:`, or a `-nowarn:` line without a reason, in `csc.rsp` — remove; write the reason.

## Sources

Unity — [Naming and code style tips for C# scripting](https://unity.com/how-to/naming-and-code-style-tips-c-scripting-unity) ·
[C# compiler (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/csharp-compiler.html) · [C# compiler (6.6)](https://docs.unity3d.com/6000.6/Documentation/Manual/csharp-compiler.html) ·
[Roslyn analyzers (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/roslyn-analyzers.html) · [csc.rsp and custom scripting symbols](https://docs.unity3d.com/6000.3/Documentation/Manual/custom-scripting-symbols.html) ·
[What's new in 6.5](https://docs.unity3d.com/6000.5/Documentation/Manual/WhatsNewUnity65.html) · [What's new in 6.6](https://docs.unity3d.com/6000.6/Documentation/Manual/WhatsNewUnity66.html).
Microsoft — [Microsoft.Unity.Analyzers rule index](https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md) ·
[Microsoft.Unity.Analyzers on NuGet](https://www.nuget.org/packages/Microsoft.Unity.Analyzers) ·
[C# compiler options for errors and warnings](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/compiler-options/errors-warnings).

See also: [standards/unity-patterns.md](standards/unity-patterns.md) ·
[standards/assemblies.md](standards/assemblies.md) · [standards/async.md](standards/async.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[development/testing.md](development/testing.md) · [operations/ci-pipeline.md](operations/ci-pipeline.md)
