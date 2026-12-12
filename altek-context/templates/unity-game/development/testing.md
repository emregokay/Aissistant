# Testing

What {{PROJECT_NAME}} tests, with which Unity tool, where each test lives, how it is named and gated, and how
often it runs. Test assembly settings are in [standards/assemblies.md](standards/assemblies.md), CI workflow
wiring in [operations/ci-pipeline.md](operations/ci-pipeline.md), and the Sim contract that makes tests cheap
in [architecture/sim-view-separation.md](architecture/sim-view-separation.md).

## 1. Tool set (Unity 6.3 LTS)

| Tool | Package · version | Version rule | Used for |
|---|---|---|---|
| Unity Test Framework (UTF) | `com.unity.test-framework`, a core package since 6.2 (docs: the 1.9.x line) | the version the editor ships; never a `2.0.x-exp` build (experimental, never released) | EditMode and PlayMode tests on NUnit |
| Code Coverage | `com.unity.testtools.codecoverage` 1.3.0 | exact pin | line coverage of the Sim, Editor runs only |
| Performance Testing | `com.unity.test-framework.performance` 3.6.0 | exact pin on 6000.3 (a core 6.6 package on 6000.6) | `[Performance]` measurements, GC.Alloc counts |
| UI Test Framework | `com.unity.ui.test-framework`, core 6.3 | editor-provided, never pinned | UI Toolkit panels without a scene |
| Input test fixture | `InputTestFixture`, Input System 1.20 | ships with the Input System | device input on an isolated Input System ([standards/input.md](standards/input.md)) |

## 2. Which test

| Change | Test | Assembly · attribute |
|---|---|---|
| Sim rule, intent, reject code, economy or progression formula | unit test built with `new`, fakes and a fixed seed | `Tests.EditMode` · `[Test]`, `[TestCase]` |
| state machine table | one case per row plus at least one rejected trigger ([state-machines-and-behavior](standards/state-machines-and-behavior.md)) | `Tests.EditMode` · `[TestCaseSource]` |
| ScriptableObject Def or Config | `DataValidationTests` ([scriptable-object-data](standards/scriptable-object-data.md)) | `Tests.EditMode` · `[Test]` |
| assembly graph | `AssemblyGraphTests` ([assemblies](standards/assemblies.md)) | `Tests.EditMode` · `[TestCase]` |
| save format | one fixture per schema version plus one corrupted file per slot ([save-system](standards/save-system.md)) | `Tests.EditMode` (migration steps) · `Tests.PlayMode` nightly (files) |
| MonoBehaviour lifecycle, physics, animation events, frame timing | integration test in a minimal test scene | `Tests.PlayMode` · `[UnityTest]` |
| scene set, composition root | smoke test ([scene-flow](architecture/scene-flow.md), [dependency-injection](architecture/dependency-injection.md)) | `Tests.PlayMode` · `[UnityTest]` |
| per-frame Sim entry point | performance test with `.GC()` (§6) | `Tests.EditMode` · `[Test, Performance]` |
| input handling | an `InputTestFixture` subclass ([input](standards/input.md)) | EditMode or PlayMode |
<!-- IF:unity.multiplayer -->
| replicated feature | late-join test on the adapter's plain-C# mirror, no network ([netcode-adapter](examples/netcode-adapter.md) §6); host plus late joiner is a manual check (§7) | `Tests.EditMode` · `[Test]` |
<!-- /IF -->
<!-- IF:unity.ui=uitk or unity.ui=mixed -->
| UI Toolkit screen | UI Test Framework fixture (§3) | `Tests.EditMode` · `[Test]` |
<!-- /IF -->

HARD RULE: a Sim test is an EditMode `[Test]` that builds its subject with `new`, fakes and a fixed seed; a
Sim test that needs a scene, a frame yield, `[UnityTest]` or a DI container is a layering defect, fixed in the
Sim and not in the test.

- A bug fix starts with a test that fails on the unfixed code and passes after the fix.
- `[UnityTest]` only when a frame or time yield is required; Edit Mode tests cannot run coroutines.
- Async code is tested with `async Task` test methods (UTF ≥ 1.3.0); `.Wait()` and `.Result` never appear.
- PlayMode tests wait on frames (`yield return null`, `new WaitForFixedUpdate()`) or on a condition with a
  frame cap of 600 frames (kit heuristic), never on seconds.
- Pixels, VFX timing and animation feel are not asserted by automated tests — they are rows of the feature's
  manual playtest list; UI logic is tested through its ViewModel or presenter.

HARD RULE: test code never reads wall-clock time or unseeded randomness — `WaitForSeconds(`,
`WaitForSecondsRealtime(`, `Time.time`, `Time.realtimeSinceStartup`, `DateTime.Now`, `UnityEngine.Random`
and `System.Random` do not appear under `Assets/_Project/Tests`.

## 3. Writing a test

- One test class per class under test, named `<ClassUnderTest>Tests`, in
  `Assets/_Project/Tests/EditMode/<Feature>/` with namespace `{{ROOT_NAMESPACE}}.Tests.EditMode.<Feature>`
  (PlayMode mirrors it).
- Method names state behaviour as `<Action>_<Condition>_<Expected>`, e.g.
  `Purchase_NotEnoughGold_RejectsAndKeepsGold`.
- Arrange–Act–Assert, one behaviour per test, NUnit constraint asserts (`Assert.That(x, Is.EqualTo(y))`); a
  test without an assert is rejected.
- A fresh subject per test from `[SetUp]`; no mutable `static` field in a test class.
- Seeds come from [architecture/sim-view-separation.md](architecture/sim-view-separation.md) §Randomness;
  time advances only through `Tick(dt)` at the `SimDriver` step.
- Fakes are hand-written classes implementing Sim interfaces (`FakeClock`, `FakeSaveStore`) in
  `Tests/EditMode/Fakes/`; no container in unit tests
  ([architecture/dependency-injection.md](architecture/dependency-injection.md)).
- An expected error log is declared with `LogAssert.Expect(LogType.Error, …)`; any other error log fails the
  test; `LogAssert.ignoreFailingMessages = true` is banned.

```csharp
using NUnit.Framework;

namespace {{ROOT_NAMESPACE}}.Tests.EditMode.Combat
{
    public sealed class AbilityCooldownTests
    {
        private const float k_Step = 0.02f;   // SimDriver fixed step
        private AbilityCooldown _cooldown;

        [SetUp]
        public void SetUp() => _cooldown = new AbilityCooldown(cooldownSeconds: 1f);

        [Test]
        public void Use_DuringCooldown_ReturnsOnCooldown()
        {
            _cooldown.TryUse();
            Advance(0.5f);
            Assert.That(_cooldown.TryUse(), Is.EqualTo(UseResult.OnCooldown));
        }

        private void Advance(float seconds)
        {
            int steps = (int)System.Math.Round(seconds / k_Step);
            for (int i = 0; i < steps; i++) _cooldown.Tick(k_Step);
        }
    }
}
```

<!-- IF:unity.ui=uitk or unity.ui=mixed -->
- UI Toolkit: the test asmdef references `Unity.UI.TestFramework.Runtime` and `Unity.UI.TestFramework.Editor`;
  `UITestFixture` hosts a panel without an EditorWindow, `RuntimeUITestFixture` a runtime panel; the test sets
  `panelSize`, drives `simulate.Click(element)` and `simulate.FrameUpdate()`, and asserts ViewModel state,
  never pixels ([examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md)).
<!-- /IF -->
<!-- IF:unity.ui=ugui or unity.ui=mixed -->
- uGUI: the presenter is plain C# tested in EditMode against a fake view interface
  ([standards/ui.md](standards/ui.md)).
<!-- /IF -->

## 4. Coverage priorities and gate

- Priority for new tests: (1) state machine tables; (2) economy and progression formulas at 0, at the
  maximum and at maximum + 1; (3) the save migration chain; (4) event trigger conditions — fires when it
  must, stays silent when it must not; (5) every reject code of every intent.
- Gate: `{{ROOT_NAMESPACE}}.Sim*` assemblies reach ≥ 80 % line coverage (kit heuristic), read from the
  OpenCover `Summary/@sequenceCoverage` of Code Coverage 1.3 over the EditMode and PlayMode runs.
- Branch coverage is never gated — the package reports it as 0. Coverage runs add `-debugCodeOptimization`
  and `--burst-disable-compilation`; Code Coverage measures Editor runs only, never a Player.

## 5. Running tests

```bash
# Unity = the {{UNITY_VERSION}} editor binary; run from the Unity project root
Unity -batchmode -nographics -projectPath . -runTests -testPlatform EditMode \
  -testResults out/editmode.xml -debugCodeOptimization --burst-disable-compilation \
  -enableCodeCoverage -coverageResultsPath out/cov \
  -coverageOptions "generateAdditionalMetrics;assemblyFilters:+{{ROOT_NAMESPACE}}.Sim*;dontClear"
# PlayMode in the Editor: the same line with -testPlatform PlayMode -testResults out/playmode.xml
# Player on the lead platform (nightly, no coverage):
Unity -batchmode -projectPath . -runTests -testPlatform <BuildTarget> -testResults out/player.xml
```

- `-quit` never accompanies `-runTests`. Subsets: `-testFilter`, `-testCategory`, `-assemblyNames`; order:
  `-randomOrderSeed <n>`; loops: `-repeat <n>`; player runs: `-testSettingsFile`, `-playerHeartbeatTimeout`
  (600 s default). Interactive runs: Window > General > Test Runner.

HARD RULE: CI gates on the NUnit XML result — `failed="0"` and `inconclusive="0"` — because Unity defines no
common exit codes; a gating run never passes `-retry`.

## 6. Performance tests

- `[Test, Performance, Version("1")]` with `Measure.Method(...).WarmupCount(5).MeasurementCount(20)
  .IterationsPerMeasurement(10).GC().Run()` (counts: kit heuristic); `.GC()` adds the GC.Alloc count, which is
  0 for per-frame Sim entry points ([standards/memory-and-pooling.md](standards/memory-and-pooling.md)).
- Scenes: `[UnityTest, Performance]` with `yield return Measure.Frames().ProfilerMarkers(...).Run()` over the
  `PerfMarkers` names of [standards/performance-budgets.md](standards/performance-budgets.md).
- `Version("n")` is bumped when the measured code path changes meaning, which restarts its baseline.
- Runs use one Quality level, VSync off and hardware reporting off; results go to
  `-perfTestResults out/perf.json`.
- The nightly job compares medians with the last release baseline; a median > 10 % slower (kit heuristic)
  fails it and starts the triage of [development/profiling-workflow.md](development/profiling-workflow.md).

## 7. Cadence

| Run | Trigger | Contents |
|---|---|---|
| local | before every PR | EditMode suite; PlayMode suite when View, scenes, physics or Net changed |
| PR | every push to a PR branch | EditMode and PlayMode in the Editor, coverage gate, `AssemblyGraphTests`, `DataValidationTests` |
| nightly | once a day on the main branch | Player run on the lead platform of `{{PLATFORMS}}`; `-repeat 3` flake hunt (kit heuristic); one `-randomOrderSeed` run; performance tests; save fixtures; golden replay when the determinism tier is not `none` |
<!-- IF:unity.dots -->
| nightly, DOTS | once a day on the main branch | EditMode and PlayMode with Burst compilation and safety checks forced on ([ecs-decision](architecture/ecs-decision.md)) |
<!-- /IF -->
| release candidate | every RC build | the nightly set on each platform in `{{PLATFORMS}}` |
<!-- IF:unity.multiplayer -->
| release candidate, multiplayer | every RC build and every netcode package upgrade | manual host plus late-joining client check in Multiplayer Play Mode 2.0 ([netcode-architecture](architecture/netcode-architecture.md) §6); no automated two-peer `[UnityTest]` is required |
<!-- /IF -->

- A test the nightly finds flaky gets `[Ignore("<issue-id>: flaky")]` within 1 working day and is fixed or
  deleted within 5 working days (kit heuristic); an `[Ignore]` without an issue id is rejected.

## Anti-patterns

- `[UnityTest]` or `yield return null` in a Sim test → `[Test]` on the plain C# subject.
- `new WaitForSeconds(` or `WaitForSecondsRealtime(` under `Assets/_Project/Tests` → frame or condition waits.
- `UnityEngine.Random`, `System.Random`, `DateTime.Now` in a test → `new SeededRandom(42)`, `FakeClock`.
- `-retry` in a gating command; `-quit` with `-runTests`; a coverage run without `-debugCodeOptimization`.
- `"com.unity.test-framework": "2.0` in `Packages/manifest.json` → the version the editor ships.
- `LogAssert.ignoreFailingMessages = true` → `LogAssert.Expect(`.
- `.Wait()` or `.Result` in a test → an `async Task` test method.
- `[Ignore]` without an issue id; `Assert.Pass()`; a test without an assert.
- A gate on branch coverage → line coverage of the Sim assemblies.

## Sources

- Unity Manual 6.3 — Edit Mode vs Play Mode tests — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/edit-mode-vs-play-mode-tests.html
- Unity Manual 6.3 — Test Framework command-line reference — https://docs.unity3d.com/6000.3/Documentation/Manual/test-framework/reference-command-line.html
- Unity Test Framework 1.9 changelog — https://docs.unity3d.com/Packages/com.unity.test-framework@1.9/changelog/CHANGELOG.html
- Code Coverage 1.3 — batchmode — https://docs.unity3d.com/Packages/com.unity.testtools.codecoverage@1.3/manual/CoverageBatchmode.html
- Performance Testing 3.6 — https://docs.unity3d.com/Packages/com.unity.test-framework.performance@3.6/manual/index.html
- UI Test Framework — https://docs.unity3d.com/Packages/com.unity.ui.test-framework@6.3/manual/index.html

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/assemblies.md](standards/assemblies.md) · [operations/ci-pipeline.md](operations/ci-pipeline.md) ·
[development/feature-checklist.md](development/feature-checklist.md) ·
[development/profiling-workflow.md](development/profiling-workflow.md)
