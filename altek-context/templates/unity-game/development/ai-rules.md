# AI rules — agent contract

The per-task contract an agent follows in {{PROJECT_NAME}} ("add X", "fix Y", "make Z faster"): reading
order, layer decision, reuse, ban-list grep, authority check, tests, performance note, assets, context sync
and scope. Definition of done: [development/feature-checklist.md](development/feature-checklist.md); every
rule named here lives in the doc it links.

## Pre-flight reading

1. [INDEX.md](INDEX.md) — the task's routing row names the docs to read in full.
2. [PROJECT_MAP.md](PROJECT_MAP.md) — real folders, asmdefs, scenes, packages and recorded choices.
3. For any code change: [game-architecture](architecture/game-architecture.md),
   [sim-view-separation](architecture/sim-view-separation.md), [assemblies](standards/assemblies.md),
   [unity-patterns](standards/unity-patterns.md), [csharp-style](standards/csharp-style.md),
   [testing](development/testing.md) and [feature-checklist](development/feature-checklist.md).
<!-- IF:unity.multiplayer -->
4. For anything replicated: [netcode-architecture](architecture/netcode-architecture.md),
   [netcode-selection](multiplayer/netcode-selection.md) and the rules doc of {{NETCODE}}.
<!-- /IF -->

## Place the change

| Role of the code | Assembly (folder under `Assets/_Project/Scripts/`) | Owner |
|---|---|---|
| rule, outcome, state, state machine, economy formula | `{{ROOT_NAMESPACE}}.Sim` — plain C#, no engine | [sim-view-separation](architecture/sim-view-separation.md) |
| content definition, balance number | `{{ROOT_NAMESPACE}}.Data` — ScriptableObject Def or Config | [scriptable-object-data](standards/scriptable-object-data.md) |
| composition root, service (save, scene flow, audio, time) | `{{ROOT_NAMESPACE}}.Core` | [game-architecture](architecture/game-architecture.md) |
| presentation: MonoBehaviour, VFX, SFX, animation bridge | `{{ROOT_NAMESPACE}}.View` | [unity-patterns](standards/unity-patterns.md) |
| screen, presenter, view model ({{UI_SYSTEM}}) | `{{ROOT_NAMESPACE}}.UI` | [ui](standards/ui.md) |
| inspector, importer, menu tool | `{{ROOT_NAMESPACE}}.Editor` | [assemblies](standards/assemblies.md) |
<!-- IF:unity.multiplayer -->
| `NetworkBehaviour` adapter, RPC, replicated field ({{NETCODE}}) | `{{ROOT_NAMESPACE}}.Net` | [netcode-architecture](architecture/netcode-architecture.md) |
<!-- /IF -->

- The question for every branch: "does it decide an outcome?" — yes → Sim. View, UI and Net branches only
  choose how to show or send.
- Work order: Sim type and rule → EditMode tests → Data Def/Config and its mapping → Core wiring → View and
  UI → Net adapter → PlayMode test → performance note → context sync; one commit per layer, in that order.

HARD RULE: a change that needs a reference the assembly graph does not allow adds an interface in Sim with its
implementation in Core or View, or stops (§Scope, stop and ask); it never edits an `.asmdef` reference list,
never gives Sim an engine reference and never moves the rule into a MonoBehaviour.

## Reuse before creating

| Need | Use | Never |
|---|---|---|
| randomness in Sim | the injected `IRandom` (`SeededRandom`) | `UnityEngine.Random`, `System.Random` |
| time in Sim | `Tick(float dt)` from `SimDriver`; `IClock` | `Time.deltaTime`, `DateTime.Now`, `Stopwatch` |
| a service | constructor parameters; a scene object gets its services from the `SceneContext` passed to `ISceneRoot.InitializeAsync` | `static … Instance`, `FindObjectOfType`, a service locator |
| an item, enemy, level or balance value | a new SO asset of an existing Def or Config type | a code constant, a `switch` over content names |
| react to a Sim change | the Sim's C# event and its `readonly struct` payload | polling Sim state in `Update` |
| spawn and despawn | the feature's `ObjectPool<T>` | `Instantiate(` / `Destroy(` per spawn |
| a delay or async flow | `Awaitable` with `destroyCancellationToken` | `Invoke("…", t)`, a string coroutine, `async void` |
| persist progress | `ISaveService` | `PlayerPrefs.Set*`, `File.WriteAllText(` in feature code |

HARD RULE: before adding a type the agent greps for its role
(`grep -rnE "(class|interface) [A-Za-z0-9_]*(Service|Pool|Def|Config)" Assets/_Project/Scripts`) and extends
the existing one; a parallel `…Manager`, a second pool type or a duplicate Def is rejected.

## Ban-list grep

Run from the Unity project root (`{{REPO_ROOT}}`) before the PR. Greps 1–5 return 0 hits in the files the task
touched; every hit of grep 6 sits where its owner doc allows it. Rules no grep can see (`GetComponent`
reachable from `Update`, per-frame allocation) are boxes of the feature checklist.

```bash
S=Assets/_Project/Scripts
g() { grep -rnE --include='*.cs' --exclude-dir=Editor "$1" "${2:-$S}"; }
g 'GameObject\.Find|Find(First|Any)?Objects?(OfType|ByType)|FindWithTag|transform\.Find\(' # 1
g '(Invoke|InvokeRepeating)\(("|nameof)|SendMessage(Upwards)?\(|BroadcastMessage\(|StartCoroutine\("' # 2
g 'Resources\.Load|DontDestroyOnLoad\(|static [^=;(]* Instance[ ;={]|Input\.Get(Key|Axis|Button)' # 3
g '\.tag ==|\.tag\.Equals\(' # 4
g 'UnityEngine|(^|[^A-Za-z_])Time\.|DateTime\.(Now|UtcNow)|Stopwatch|System\.Random' "$S/Sim" # 5
g 'async void|GC\.Collect\(|Camera\.main|Debug\.Log|SceneManager\.LoadScene' # 6: review each hit
```

- Owners: 1, 2 and 4 [unity-patterns](standards/unity-patterns.md); 3
  [folder-structure](architecture/folder-structure.md), [scene-flow](architecture/scene-flow.md),
  [dependency-injection](architecture/dependency-injection.md), [input](standards/input.md); 5
  [sim-view-separation](architecture/sim-view-separation.md); 6 [async](standards/async.md),
  [memory-and-pooling](standards/memory-and-pooling.md) and scene-flow (the only scene loader).

HARD RULE: the greps pass before the PR is opened; a pre-existing hit outside the task's files is listed in
the PR description, never fixed silently and never copied.

<!-- IF:unity.multiplayer -->
## Authority check

Before a networked change is written, the agent fills this block for the PR description from
[architecture/netcode-architecture.md](architecture/netcode-architecture.md) and the {{NETCODE}} rules doc:

```text
## Authority
intent     : <IntentName> — client → server; payload has no player id (sender = connection)
decides    : Sim on the <server | host>; reject codes <CODE_A>, <CODE_B>
replicates : <state field | one-shot event> via <{{NETCODE}} primitive> — per the netcode rules table
late join  : <how a joining client receives the current state>
solo       : the single-player path makes the same Sim call without the Net assembly
```

HARD RULE: a networked change without the Authority block, or whose `decides` line contradicts the authority
model recorded in netcode-architecture.md, is not merged.
<!-- /IF -->

## Tests and gates

- The change brings the tests [development/testing.md](development/testing.md) assigns to it; a bug fix
  starts with a test that fails on the unfixed code.
- Locally, before the PR: a batchmode compile with zero warnings and the EditMode suite with 0 failures;
  the PlayMode suite too when View, scenes, physics or Net changed (command lines in testing.md).

HARD RULE: an agent task never edits `Assets/csc.rsp`, a `.ruleset`, `.editorconfig` severities, Project
Settings, a budget number or the coverage threshold to make its own change pass; a test it broke is fixed,
never deleted, `[Ignore]`d or loosened.

## Performance note

Required when the change touches `Update`/`LateUpdate`/`FixedUpdate` code, a per-spawn or per-projectile path,
a material or a shader, or when the task says "faster". Budgets and proof:
[standards/performance-budgets.md](standards/performance-budgets.md); capture procedure:
[development/profiling-workflow.md](development/profiling-workflow.md).

```text
## Performance
rows     : <PerfMarkers name> · <budget row>
capture  : <reference device> · Development Build · <scene> · <n> frames · <before>.data / <after>.data
result   : median <a> → <b> ms · max <a> → <b> ms · GC.Alloc per gameplay frame <x> B → 0 B
not measured: <marker> in <scene> on <device>    (replaces capture and result when no capture exists)
```

HARD RULE: without a device capture the block reads `not measured`, and the PR claims no speed-up, no hitch
fix and no allocation fix.

## Assets, scenes and prefabs

- Names and import Presets: [standards/asset-pipeline.md](standards/asset-pipeline.md); prefabs:
  [standards/prefab-conventions.md](standards/prefab-conventions.md); `.meta` files and YAML merge:
  [standards/version-control.md](standards/version-control.md).
- Scenes, prefabs and SO assets are created by Editor code in `{{ROOT_NAMESPACE}}.Editor`
  (`AssetDatabase.CreateAsset`, `PrefabUtility.SaveAsPrefabAsset`, `EditorSceneManager.SaveScene`) or by
  numbered Editor steps in the PR description for a human to run.

HARD RULE: the agent never creates or restructures `.unity`, `.prefab` or `.asset` YAML by text and never
edits a `.meta` GUID — fileID and GUID references break without a compile error; changing one scalar
value in an existing SO asset is the only allowed text edit.

## Context sync (same change)

| Change | Update |
|---|---|
| new doc under `ai-context/` | [INDEX.md](INDEX.md): numbering and a routing row |
| new asmdef, scene, `SceneSet`, service, entry point or package; a changed recorded choice (UI system, DI container, netcode, determinism tier, Sim tick mode) | [PROJECT_MAP.md](PROJECT_MAP.md); for a choice also its owner doc |
| rule knowingly left violated | `## Known deviations` row in the owning doc: rule · reality · evidence `file:line` · recommendation |
| rule added or changed | owner doc → the greps above → [feature-checklist](development/feature-checklist.md) → INDEX Rules summary and the `CLAUDE.md`/`AGENTS.md` digest (top-10 rules only) |

HARD RULE: a task that changes a contract described in `ai-context/` updates that doc in the same change;
"docs later" is a defect.

## Scope, stop and ask

- Only what the task asks: improvements go under `Follow-ups` in the PR description, never into the diff; no
  renames or reformatting in files the task does not need; one feature per PR.

| Situation | Action |
|---|---|
| a forbidden assembly edge, or a `HARD RULE` would break | stop; propose the interface or a Known deviations row |
| a new package, a package or editor version change, a render-pipeline or Player setting | stop; a separate PR (pins in PROJECT_MAP.md, settings in [project-settings](standards/project-settings.md)) |
| the shape of saved data changes | stop unless the migration step and its fixture land in the same PR ([save-system](standards/save-system.md)) |
| a key, token, App ID or project ID value is needed | stop; name the config slot or env var; never paste a value |
| the docs contradict the code | report it with `file:line`; the code is reality until the doc is fixed |
<!-- IF:unity.multiplayer -->
| an RPC or replicated-field signature changes | stop; mixed-version clients break — the owner decides the protocol bump |
<!-- /IF -->

## Anti-patterns

- A rule `if` in a MonoBehaviour "as a quick fix" → move it to Sim with an EditMode test.
- A new `…Manager` singleton beside an existing service → extend the service.
- A balance number typed into code → a Config field on the SO.
- `[Ignore]`, a deleted assert or a widened tolerance to turn CI green → fix the code.
- "Optimised" or "faster" in a PR without the Performance block → capture, or write `not measured`.
- A banned call copied "for consistency with the file" → the replacement named by the owner doc.

## Sources

- Unity Manual 6.3 — Edit Mode vs Play Mode tests — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html
- Unity — C# naming and code style tips — https://unity.com/how-to/naming-and-code-style-tips-c-scripting-unity
- Microsoft.Unity.Analyzers rule index — https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md
- Meszaros, xUnit Test Patterns — Humble Object — http://xunitpatterns.com/Humble%20Object.html
- Profile Analyzer 1.2 manual — https://docs.unity3d.com/Packages/com.unity.performance.profile-analyzer@1.2/manual/index.html

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[development/testing.md](development/testing.md) ·
[development/profiling-workflow.md](development/profiling-workflow.md) ·
[standards/unity-patterns.md](standards/unity-patterns.md) · [INDEX.md](INDEX.md)
