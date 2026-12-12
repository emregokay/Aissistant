# Assemblies (asmdef)

Which assembly definitions exist, what each may reference and how the graph is enforced by the compiler and
by a test. Layer responsibilities live in [architecture/game-architecture.md](architecture/game-architecture.md),
the folder tree in [architecture/folder-structure.md](architecture/folder-structure.md), test strategy in
[development/testing.md](development/testing.md); [PROJECT_MAP.md](PROJECT_MAP.md) records this project's set.

## Assembly set

`name` and `rootNamespace` are identical; the file is `<name>.asmdef` at the root of its layer folder. The
layer graph is owned by [architecture/game-architecture.md](architecture/game-architecture.md); this table is
its asmdef form plus the Editor and test assemblies.

| Assembly | Holds | May reference (complete list) |
|---|---|---|
| `{{ROOT_NAMESPACE}}.Sim` | rules, state, state machines, interfaces Sim needs from outside (`IRandom`, …) | no project assembly; only `Unity.Mathematics` and the engine-free libraries [PROJECT_MAP.md](PROJECT_MAP.md) lists |
| `{{ROOT_NAMESPACE}}.Data` | ScriptableObject definitions and their mapping to Sim config | Sim |
| `{{ROOT_NAMESPACE}}.Core` | services: save, scene flow, audio, time; the interfaces the root binds | Sim, Data |
| `{{ROOT_NAMESPACE}}.View` | presentation MonoBehaviours, VFX/SFX bridges | Sim, Data, Core |
| `{{ROOT_NAMESPACE}}.UI` | screens, presenters and view models | Sim, Data, Core |
| `{{ROOT_NAMESPACE}}.App` | the composition root only (`GameBootstrap` / `RootLifetimeScope`) | every runtime project assembly, incl. Net and `Platform.<X>`; referenced only by `Tests.PlayMode` |
| `{{ROOT_NAMESPACE}}.Editor` | inspectors, importers, menu tools | any runtime assembly above |
| `{{ROOT_NAMESPACE}}.Tests.EditMode` | EditMode tests (Sim first) | assemblies under test + test runner |
| `{{ROOT_NAMESPACE}}.Tests.PlayMode` | PlayMode tests | assemblies under test + test runner |

<!-- IF:unity.multiplayer -->
- `{{ROOT_NAMESPACE}}.Net` holds the `{{NETCODE}}` adapters and references Sim, Data, Core and the netcode
  package; View and UI never reference Net
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
<!-- /IF -->
<!-- IF:unity.dots -->
- `{{ROOT_NAMESPACE}}.Sim.Jobs` holds Burst jobs that implement Sim interfaces — the one Sim-named assembly
  with engine, Burst, Collections and Jobs references; `allowUnsafeCode` only for a custom container; Sim
  never references it, the App composition root wires it ([architecture/ecs-decision.md](architecture/ecs-decision.md)).
<!-- /IF -->
- A layer may split by feature (`{{ROOT_NAMESPACE}}.Sim.Combat`): the split keeps the layer's settings and
  allowed references, and feature assemblies of one layer reference each other in one direction only.

HARD RULE: every `.cs` file under `Assets/_Project/` compiles into a project asmdef — `Assembly-CSharp`,
`Assembly-CSharp-firstpass` and `Assembly-CSharp-Editor` hold zero project files (asmdef assemblies cannot
reference them, so code there escapes every rule below).

## Reference rules

HARD RULE: `{{ROOT_NAMESPACE}}.Sim` sets `"noEngineReferences": true` and references no project assembly —
only `Unity.Mathematics` and the engine-free libraries PROJECT_MAP.md lists; the flag is never turned off to
make a `UnityEngine` call compile.

HARD RULE: an asmdef `references` entry that the table does not allow (View ↔ UI, Core → a presentation
assembly, any upward edge) is a defect; Unity rejects cycles at compile time.

- Sim therefore has no `Debug`, `Mathf`, `Vector3`, `Time` or `UnityEngine.Random`: logging, time and
  randomness arrive through Sim interfaces ([architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
  With `Unity.Mathematics`, avoid its `Vector3` conversion operators; they need `UnityEngine`.
- A call against the arrows goes through an interface declared in the lower assembly (Sim or Core) and
  implemented in the higher one. Core never references View, UI or Net; how presentation receives Core
  services: [architecture/dependency-injection.md](architecture/dependency-injection.md).
- A third-party package is referenced only by the assemblies [PROJECT_MAP.md](PROJECT_MAP.md) lists for it.
- Internals leave an assembly only toward tests:
  `[assembly: InternalsVisibleTo("{{ROOT_NAMESPACE}}.Tests.EditMode")]` in an `AssemblyInfo.cs` beside the
  asmdef; never toward a runtime assembly.

## asmdef settings

| Field | Runtime layers | `Sim` | `Editor` | Tests |
|---|---|---|---|---|
| `references` | `GUID:` entries (Inspector "Use GUIDs" on) | `[]` or Mathematics | `GUID:` entries | assemblies under test + `UnityEngine.TestRunner`, `UnityEditor.TestRunner` |
| `autoReferenced` | `false` | `false` | `false` | `false` |
| `noEngineReferences` | `false` | **`true`** | `false` | `false` |
| `includePlatforms` | `[]` | `[]` | `["Editor"]` | EditMode `["Editor"]`, PlayMode `[]` |
| `overrideReferences` / `precompiledReferences` | `false` / `[]` | `false` / `[]` | `false` / `[]` | `true` / `["nunit.framework.dll"]` |
| `defineConstraints` | `[]`, a package symbol, or a platform symbol on adapter asmdefs (below) | `[]` | `[]` | `["UNITY_INCLUDE_TESTS"]` |
| `allowUnsafeCode` | `false` unless PROJECT_MAP.md records the reason | `false` | `false` | `false` |

```json
{
  "name": "{{ROOT_NAMESPACE}}.Sim",
  "rootNamespace": "{{ROOT_NAMESPACE}}.Sim",
  "references": [],
  "includePlatforms": [],
  "excludePlatforms": [],
  "allowUnsafeCode": false,
  "overrideReferences": false,
  "precompiledReferences": [],
  "autoReferenced": false,
  "defineConstraints": [],
  "versionDefines": [],
  "noEngineReferences": true
}
```

- `"autoReferenced": false` everywhere: no predefined assembly sees project code.
- An adapter for an optional package lives in its own asmdef gated by that package, not in `#if` blocks
  spread through Core (a version expression like `"1.5.0"` means "1.5.0 or newer"):

```json
"versionDefines": [
  { "name": "com.unity.localization", "expression": "1.5.0", "define": "HAS_LOCALIZATION" }
],
"defineConstraints": ["HAS_LOCALIZATION"]
```

- Exception: platform and server adapter asmdefs (`{{ROOT_NAMESPACE}}.Platform.<X>`,
  `{{ROOT_NAMESPACE}}.Net.<X>`, `{{ROOT_NAMESPACE}}.Net.Server`) add `defineConstraints` with a symbol that
  only their Build Profiles set (`PLATFORM_STEAM`, `UNITY_SERVER`) and may narrow `includePlatforms` to those
  targets plus Editor; they reference Sim, Data, Core and their vendor package, like View and Net. Every
  other assembly keeps its layer's settings.

## Editor and test isolation

HARD RULE: no runtime assembly references an Editor or test assembly; `UnityEditor` appears in a runtime
assembly only inside `#if UNITY_EDITOR` … `#endif` blocks that change no player behaviour.

- Special folders stop working below an asmdef: an `Editor/` folder inside a runtime asmdef's tree compiles
  into that runtime assembly, so it holds its own `<layer>.Editor.asmdef` with `includePlatforms: ["Editor"]`.
- Test assemblies compile only when `UNITY_INCLUDE_TESTS` is defined, so normal player builds exclude them;
  input tests also reference `Unity.InputSystem.TestFramework` ([standards/input.md](standards/input.md)).

## Enforcement

- The compiler enforces `noEngineReferences`, platforms and cycles; the batchmode compile in CI
  ([operations/ci-pipeline.md](operations/ci-pipeline.md)) fails on any violation.
- An EditMode test pins the graph with one `[TestCase]` per table row, and reads
  `{{ROOT_NAMESPACE}}.Sim.asmdef` to assert `"noEngineReferences": true`:

```csharp
using System.Linq;
using NUnit.Framework;
using UnityEditor.Compilation;

namespace {{ROOT_NAMESPACE}}.Tests.EditMode
{
    public sealed class AssemblyGraphTests
    {
        private const string k_Prefix = "{{ROOT_NAMESPACE}}.";

        [TestCase("{{ROOT_NAMESPACE}}.Sim", "Unity.Mathematics")]   // + PROJECT_MAP's engine-free libraries
        [TestCase("{{ROOT_NAMESPACE}}.Data", "{{ROOT_NAMESPACE}}.Sim")]
        [TestCase("{{ROOT_NAMESPACE}}.Core", "{{ROOT_NAMESPACE}}.Sim,{{ROOT_NAMESPACE}}.Data")]
        public void Assembly_ReferencesOnlyAllowedAssemblies(string name, string allowedCsv)
        {
            Assembly asm = CompilationPipeline.GetAssemblies(AssembliesType.PlayerWithoutTestAssemblies)
                .Single(a => a.name == name);
            bool isSim = name == k_Prefix + "Sim";            // Sim: package references count too
            string[] actual = asm.assemblyReferences.Select(r => r.name)
                .Where(r => isSim || r.StartsWith(k_Prefix))
                .ToArray();
            CollectionAssert.IsSubsetOf(actual, allowedCsv.Split(','));
        }
    }
}
```

## Anti-patterns

- A `.cs` file under `Assets/_Project/` with no `.asmdef` above it — it lands in `Assembly-CSharp`; move it
  into its layer's asmdef.
- `"noEngineReferences": false` in `{{ROOT_NAMESPACE}}.Sim.asmdef`, or `using UnityEngine;` in Sim — move the
  code to View or Core behind a Sim interface.
- `"autoReferenced": true`, or `"references": ["{{ROOT_NAMESPACE}}.Sim"]` by name — `false`; `GUID:` entries.
- `using UnityEditor;` in a runtime file outside `#if UNITY_EDITOR` — an Editor asmdef.
- Merging two assemblies to break a cycle — extract the shared interface into the lower assembly.
- Package `#if` symbols scattered through Core — one adapter asmdef with `versionDefines` + `defineConstraints`.
- `"allowUnsafeCode": true` with no reason in PROJECT_MAP.md — `false`.

## Sources

Unity — [Assembly definitions (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/assembly-definition-files.html) ·
[Assembly Definition Inspector reference](https://docs.unity3d.com/6000.3/Documentation/Manual/class-AssemblyDefinitionImporter.html) ·
[CompilationPipeline.GetAssemblies](https://docs.unity3d.com/6000.3/Documentation/ScriptReference/Compilation.CompilationPipeline.GetAssemblies.html) ·
[Edit Mode vs Play Mode tests (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html).
Other — [Unity.Mathematics asmdef](https://github.com/Unity-Technologies/Unity.Mathematics/blob/master/src/Unity.Mathematics/Unity.Mathematics.asmdef) ·
[Humble Object (Meszaros)](http://xunitpatterns.com/Humble%20Object.html).

See also: [architecture/game-architecture.md](architecture/game-architecture.md) ·
[architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[architecture/folder-structure.md](architecture/folder-structure.md) ·
[development/testing.md](development/testing.md) · [standards/csharp-style.md](standards/csharp-style.md) ·
[PROJECT_MAP.md](PROJECT_MAP.md)
