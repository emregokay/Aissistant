# Feature checklist (definition of done)

The boxes that make one change to {{PROJECT_NAME}} done — gameplay system, content type, screen, fix or
refactor — and the final verification. How to run them (reading order, layer decision, greps, Authority
block, Performance block, context sync) is [development/ai-rules.md](development/ai-rules.md); each box links
the doc that owns its rule. A box marked *(if applicable)* is skipped only when it does not apply, and the PR
names the skip.

## 1. Code

- [ ] **Layer** — every branch that decides an outcome is in `{{ROOT_NAMESPACE}}.Sim`; View and UI send
  intents and react to Sim events, with no rule `if`
  ([architecture/game-architecture.md](architecture/game-architecture.md),
  [architecture/sim-view-separation.md](architecture/sim-view-separation.md)).
- [ ] **Assemblies** — every new file compiles into the asmdef of its layer; `AssemblyGraphTests` pass
  ([standards/assemblies.md](standards/assemblies.md)).
- [ ] **Style** — zero compiler warnings and zero analyzer errors; one type per file
  ([standards/csharp-style.md](standards/csharp-style.md)).
- [ ] **Ban list** — the greps of [ai-rules](development/ai-rules.md) §Ban-list grep are clean in touched
  files, and no `GetComponent*` call is reachable from `Update`, `FixedUpdate` or `LateUpdate`
  ([standards/unity-patterns.md](standards/unity-patterns.md)).
- [ ] **Dependencies** — passed in through a constructor or `Initialize(...)`; no singleton and no
  service locator ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
- [ ] **Events** — every subscription has its mirror unsubscription; payloads follow the event contract
  ([standards/events-and-messaging.md](standards/events-and-messaging.md)).
- [ ] **Async** — `Awaitable` flows are bound to the owner's `destroyCancellationToken`
  ([standards/async.md](standards/async.md)).
- [ ] **State** *(if applicable)* — a new state machine is one transition table in Sim
  ([standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md)).
- [ ] **Statics** *(if applicable)* — static state is reset in a `SubsystemRegistration` method because domain
  reload is off ([standards/project-settings.md](standards/project-settings.md)).

## 2. Data, assets and scenes

- [ ] **Content as data** — balance numbers live in an SO Config and new content is a new SO asset; every Def
  implements `Validate`, and `DataValidationTests` pass
  ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)).
- [ ] **Assets** — names follow the prefix table and import settings come from Presets
  ([standards/asset-pipeline.md](standards/asset-pipeline.md)); every scene object is a prefab with root scale
  (1, 1, 1) and no missing reference ([standards/prefab-conventions.md](standards/prefab-conventions.md)).
- [ ] **Version control** — every new or moved asset has its `.meta` in the same commit
  ([standards/version-control.md](standards/version-control.md)).
- [ ] **Scenes** *(if applicable)* — loaded only through `SceneFlowService`; the `SceneSet` smoke test passes
  ([architecture/scene-flow.md](architecture/scene-flow.md)).
- [ ] **Save** *(if saved state changes)* — schema version bumped, migration step and fixture added
  ([standards/save-system.md](standards/save-system.md)).
<!-- IF:unity.addressables -->
- [ ] **Addressables** *(if applicable)* — group and label per the content rules; every load has its release
  ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->

## 3. Tests

- [ ] **Sim tests** — EditMode `[Test]`s cover acceptance and every reject path with a fixed seed; a bug fix
  starts with a test that fails without it ([development/testing.md](development/testing.md)).
- [ ] **State machines** *(if applicable)* — every table row and at least one rejected trigger are tested
  ([standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md)).
- [ ] **PlayMode** *(if applicable)* — only for frame, physics, scene or lifecycle behaviour; waits are frame
  based ([development/testing.md](development/testing.md)).

## 4. Performance

- [ ] **Allocation** — per-frame code allocates 0 B, verified in a device capture; spawns use a pool
  ([standards/memory-and-pooling.md](standards/memory-and-pooling.md),
  [development/profiling-workflow.md](development/profiling-workflow.md)).
- [ ] **Budgets** *(if per-frame code, a material or a shader changes)* — the Performance block of
  [ai-rules](development/ai-rules.md) is in the PR; a new per-frame subsystem has its `PerfMarkers` entry and
  split row ([standards/performance-budgets.md](standards/performance-budgets.md)).
<!-- IF:unity.render_pipeline=urp -->
- [ ] **Materials** *(if applicable)* — a new material is SRP Batcher compatible and the PR states why no
  existing material could be reused ([standards/rendering-urp.md](standards/rendering-urp.md)).
<!-- /IF -->

<!-- IF:unity.multiplayer -->
## 5. Multiplayer

- [ ] **Authority** — the decision runs in the Sim on the server or host, the `NetworkBehaviour` is an
  adapter, and the Authority block of [ai-rules](development/ai-rules.md) is in the PR
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)).
- [ ] **Late join** — the EditMode late-join test on the adapter's mirror passes
  ([examples/netcode-adapter.md](examples/netcode-adapter.md) §6); the manual host plus late-joiner
  check runs per release candidate ([development/testing.md](development/testing.md) §7).
- [ ] **Single player** — the same Sim runs without the Net assembly.
<!-- /IF -->
<!-- IF:unity.netcode=ngo -->
- [ ] **Replication** — the NetworkVariable vs RPC choice follows
  [multiplayer/ngo-rules.md](multiplayer/ngo-rules.md).
<!-- /IF -->
<!-- IF:unity.netcode=fishnet -->
- [ ] **Replication** — the SyncType vs RPC choice follows
  [multiplayer/fishnet-conventions.md](multiplayer/fishnet-conventions.md).
<!-- /IF -->

## 6. UI *(if the change touches a screen)*

- [ ] **Theme** — colours, sizes and fonts come from the single theme source; no literal values
  ([standards/ui.md](standards/ui.md)).
- [ ] **Data flow** — the screen reacts to Sim events or bindings and never polls Sim state per frame.
- [ ] **Navigation** — the screen works with a gamepad and sets its first focused element
  ([standards/input.md](standards/input.md)).
- [ ] **Accessibility** — text size floor, contrast ratio and remappable controls hold
  ([standards/accessibility.md](standards/accessibility.md)).
<!-- IF:unity.ui=uitk or unity.ui=mixed -->
- [ ] **UI Toolkit** — a ViewModel with runtime data binding and a UI Test Framework test
  ([examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md)).
<!-- /IF -->
<!-- IF:unity.ui=ugui or unity.ui=mixed -->
- [ ] **uGUI** — a plain C# presenter tested in EditMode behind a view interface; the Canvas rules hold
  ([standards/ui.md](standards/ui.md)).
<!-- /IF -->
<!-- IF:unity.localization -->
- [ ] **Localization** — every player-visible string is a String Table key; variables and plurals use Smart
  Strings; the pseudo-localization pass shows no clipped or hard-coded text
  ([standards/localization.md](standards/localization.md)).
<!-- /IF -->

<!-- IF:unity.platform.mobile -->
## 7. Mobile

- [ ] **Device** — frame time and thermal behaviour checked on the lowest-tier device; peak memory
  from a Memory Profiler snapshot stays inside its budget ([platforms/mobile.md](platforms/mobile.md)).
- [ ] **Size** — the Build Report shows the size budget kept
  ([standards/build-size-and-startup.md](standards/build-size-and-startup.md)).
<!-- /IF -->

## 8. Context

- [ ] **Context sync** — the table of [ai-rules](development/ai-rules.md) §Context sync is applied: INDEX,
  PROJECT_MAP, owner docs, Known deviations.

HARD RULE: a change is not done without its tests — a diff that touches `Assets/_Project/Scripts/Sim` and no
file under `Assets/_Project/Tests` carries a "no behaviour change" justification in the PR description; a new
rule, intent, reject code, state or Def type without a test is rejected.

HARD RULE: the local gates — a batchmode compile with zero warnings and a green EditMode suite — pass before
the PR is opened; CI is the second gate, never the first.

HARD RULE: a skipped *(if applicable)* box is named in the PR description with its reason; an unexplained skip
fails review.

## Final verification

| Check | Pass condition |
|---|---|
| Ban-list grep ([ai-rules](development/ai-rules.md)) | 0 hits in touched files; older hits listed in the PR |
| Compile | 0 warnings, 0 analyzer errors ([csharp-style](standards/csharp-style.md)) |
| EditMode and PlayMode results | NUnit XML `failed="0"` and `inconclusive="0"`; no test deleted, ignored or loosened by the change ([testing](development/testing.md)) |
| Coverage | the Sim line-coverage gate of [testing](development/testing.md) holds |
| Data | `DataValidationTests` pass; 0 missing references in touched prefabs and scenes |
| `.meta` integrity | the meta check of [version-control](standards/version-control.md) reports 0 findings |
| Performance *(if applicable)* | the Performance block shows the affected rows inside budget and 0 B GC.Alloc |
| PR description | layers touched, new Defs and assets, packages, skipped boxes, follow-ups |
<!-- IF:unity.multiplayer -->
| Multiplayer | Authority block filled; the EditMode late-join test passes |
<!-- /IF -->

## Anti-patterns

- "Tests in a follow-up PR", `[Ignore]` on a new test, a test without an assert.
- CI as the first compile of the change — the local gates never ran.
- A skipped box without a sentence in the PR description.
- A magic number "for now" in code → a Config field on the SO.
- "Works in the Editor" as proof of performance → a device capture per profiling-workflow.md.
- One new material per prop → the shared palette or atlas material of asset-pipeline.md.
- A subscription added in `OnEnable` with no `-=` in `OnDisable` → the mirror pair.
<!-- IF:unity.multiplayer -->
- A replicated feature without a late-join test → the EditMode mirror test of netcode-adapter.md §6.
<!-- /IF -->

## Sources

- Unity Manual 6.3 — Edit Mode vs Play Mode tests — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html
- Unity Manual 6.3 — Test Framework command-line reference — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/reference-command-line.html
- DeNA unity-meta-check — https://github.com/DeNA/unity-meta-check
- Unity — Optimize your game performance for consoles and PCs (Unity 6) — https://unity.com/resources/console-pc-game-performance-optimization-unity-6
- Memory Profiler 1.1 manual — https://docs.unity3d.com/Packages/com.unity.memoryprofiler@1.1/manual/index.html
- Game Accessibility Guidelines — https://gameaccessibilityguidelines.com/full-list/

See also: [development/ai-rules.md](development/ai-rules.md) ·
[development/testing.md](development/testing.md) ·
[development/profiling-workflow.md](development/profiling-workflow.md) ·
[examples/feature-example.md](examples/feature-example.md) · [INDEX.md](INDEX.md)
