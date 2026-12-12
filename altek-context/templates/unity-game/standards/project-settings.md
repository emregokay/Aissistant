# Project settings

The committed Editor and Player configuration: editor stream and package pins, Enter Play Mode, scripting
backend and stripping, Build Profiles, platform floors and the gates that hold them. Not here: the
static-reset rule that domain reload off requires ([architecture/scene-flow.md](architecture/scene-flow.md)),
serialization and `.meta` settings ([standards/version-control.md](standards/version-control.md)) and size
budgets ([standards/build-size-and-startup.md](standards/build-size-and-startup.md)).

## 1. Editor stream and packages

| Item | Rule |
|---|---|
| Editor | `{{UNITY_VERSION}}` from the 6000.3 LTS stream (supported until Dec 2027), recorded in `ProjectSettings/ProjectVersion.txt` |
| Update streams | 6000.4–6000.6 are "Supported" releases, supported only until the next release ships — adopted only through a migration ticket that names the feature needed |
| Stream change | one migration PR re-pins the editor and every package together — never an incremental bump; what else that PR may contain: [standards/version-control.md](standards/version-control.md) §6 |
| Non-core packages | exact `x.y.z` in `Packages/manifest.json`; the minor equals the one on the stream's Released packages page (6000.3: Addressables 4.0, Input System 1.20, Localization 1.5, Entities 1.4, Burst 1.8, Multiplayer Services 2.3) |
| Core packages | Test Framework (core 1.6 on 6000.3), uGUI, URP: the editor sets the version; a manifest entry for one is never hand-edited or pinned to another version |
| Record | every pin is listed in the package table of [PROJECT_MAP.md](PROJECT_MAP.md); a pin changes only in a PR that states why |

HARD RULE: `Packages/manifest.json` holds no `-exp.`, `-pre.` or `-preview` version and no package whose
registry `unity` floor is above the project editor; CI reads the registry entry
`packages.unity.com/<package-id>` for every pin and fails the PR on a violation.

<!-- IF:unity.multiplayer -->
- Netcode for GameObjects: 2.13.x for Unity 6.0–6.3 LTS; NGO 3.0 requires the Unity version stated in its
  changelog (6.x, verify at adoption) and pulls Netcode for Entities.
<!-- /IF -->

## 2. Enter Play Mode

| Stream | Unity default on entering Play Mode | Project setting |
|---|---|---|
| 6000.3 LTS | reload domain and scene | "Reload Scene only" — domain reload off |
| 6000.6 | "Reload Scene only" for new projects | the same, still set explicitly |

HARD RULE: `ProjectSettings/EditorSettings.asset` holds `m_EnterPlayModeOptionsEnabled: 1` and
`m_EnterPlayModeOptions: 1` (`EnterPlayModeOptions.DisableDomainReload`) on every stream.

- Unity recommends domain reload off since 2019.3; the 6.6 manual adds that it prepares for the removal of
  Mono and of the domain-reload mechanism. Statics then survive between Play sessions — the reset every static
  needs is owned by [architecture/scene-flow.md](architecture/scene-flow.md) §6.
- Scene reload stays on: every Play session starts from freshly loaded scenes.

## 3. Scripting backend and managed stripping

| Player › Other Settings | Dev profiles | Release profiles |
|---|---|---|
| Scripting Backend | IL2CPP | IL2CPP |
| IL2CPP Code Generation (option names since 6.2) | Optimize for code size and build time | Optimize for runtime speed |
| C++ Compiler Configuration | Release | Master |
| Managed Stripping Level | the release level | Medium or High |

HARD RULE: every shipped player is IL2CPP with Managed Stripping Level Medium or High, and Dev profiles use
the same level — a stripping defect shows up in the daily Dev build, never first in a release candidate.

- Backend and stripping level are set project-wide per target, never as a Build Profile override (§7 reads
  the project-wide values). A Mono player is a CI smoke build only, never tested or shipped as a release.
- A mobile release may switch to "Optimize for code size and build time" when its size budget is at risk
  ([standards/build-size-and-startup.md](standards/build-size-and-startup.md)); older guidance called this
  option "Faster (smaller) builds".
- A type reached only by reflection, by name or by a serializer carries `[Preserve]`. The engine-free Sim
  assembly cannot reference `UnityEngine.Scripting`, so Sim types are preserved in `link.xml` only.
- `link.xml` sits beside the asmdef whose types it protects (`Scripts/<Layer>/link.xml`) and lists types;
  `<assembly … preserve="all"/>` is allowed only for a third-party library, with an XML comment stating why.
- `StrippingSmokeTest` runs on every release build (the `*-Release` player): boot → main menu → one session →
  save and load → quit; any `MissingMethodException`, `TypeLoadException` or error log fails it.

```xml
<!-- Assets/_Project/Scripts/Sim/link.xml: replay intents are re-created from their type name -->
<linker>
  <assembly fullname="{{ROOT_NAMESPACE}}.Sim">
    <type fullname="{{ROOT_NAMESPACE}}.Sim.Replay.IntentRecord" preserve="all"/>
  </assembly>
</linker>
```

## 4. Build Profiles

- Every shipped target has two committed Build Profile assets under `Assets/Settings/`: `<Target>-Dev` and
  `<Target>-Release` (`Windows-Release`, `Android-Dev`). CI builds name a profile, never the active platform
  ([operations/ci-pipeline.md](operations/ci-pipeline.md)).
- Dev/Release differences live in the profiles' overrides (Player settings; quality and graphics since 6.1;
  diagnostics since 6.2) — build scripts never call `PlayerSettings.Set*`.
- Every profile's scene list starts with `S_Persistent` at index 0
  ([architecture/scene-flow.md](architecture/scene-flow.md)).

| Profile setting | `*-Dev` | `*-Release` |
|---|---|---|
| Development Build | on | off |
| Script Debugging, Deep Profiling Support, Autoconnect Profiler | as the capture needs ([development/profiling-workflow.md](development/profiling-workflow.md)) | off |
| Compression Method (where the target offers it) | LZ4 | LZ4HC |

HARD RULE: a `*-Release` profile has Development Build, Script Debugging, Deep Profiling Support and
Autoconnect Profiler off; a release candidate built from any other state is rejected.

## 5. Platform floors

| Target | Setting | Value | Reason |
|---|---|---|---|
| Android | Minimum API Level | 26 (Android 8.0) | Unity's floor is API 25 on 6.3 and 26 from 6.5; the `AssistiveSupport` screen reader API needs Android 8.0 |
| Windows | Graphics APIs | Direct3D12 first; Direct3D11 kept only while the PC min-spec in PROJECT_MAP.md needs it | Direct3D12 is the Windows default since 6.1 |
| Every target | Render pipeline | `{{RENDER_PIPELINE}}` (URP baseline); the Built-in Render Pipeline and Dynamic Batching are deprecated since 6.5 | [standards/rendering-urp.md](standards/rendering-urp.md) |

<!-- IF:unity.platform.mobile -->
- Target API level, 16 KB page support and store deadlines: [platforms/mobile.md](platforms/mobile.md).
<!-- /IF -->
<!-- IF:unity.platform.console -->
- Console Player settings come from the platform holder's documentation (NDA); the kit records only
  engine-side behaviour ([platforms/console-notes.md](platforms/console-notes.md)).
<!-- /IF -->

## 6. Settings owned by other docs

| Setting | Owner |
|---|---|
| Editor › Asset Serialization Mode (Force Text) and Version Control Mode (Visible Meta Files) | [standards/version-control.md](standards/version-control.md) |
| Player › Active Input Handling | [standards/input.md](standards/input.md) |
| Player › Use Incremental GC | [standards/memory-and-pooling.md](standards/memory-and-pooling.md) |
| Time and Physics settings | [standards/physics-and-animation.md](standards/physics-and-animation.md) |
| URP Asset, Quality levels, Graphics settings, shader stripping, Strict Shader Variant Matching | [standards/rendering-urp.md](standards/rendering-urp.md) |
| Frame cap (`vSyncCount`, `targetFrameRate`), written at runtime by Boot | [standards/performance-budgets.md](standards/performance-budgets.md) |
| `Assets/csc.rsp`, analyzers, warnings as errors | [standards/csharp-style.md](standards/csharp-style.md) |
| Services › Cloud Diagnostics (on by default in new 6.2+ projects) | on only when it is the crash reporter chosen in [operations/crash-telemetry-privacy.md](operations/crash-telemetry-privacy.md); off when Sentry or Backtrace is |

## 7. Gates

- `ProjectSettingsTests` (EditMode, `{{ROOT_NAMESPACE}}.Tests.EditMode`) asserts §2 and §3 and the
  serialization values of [standards/version-control.md](standards/version-control.md). A PR that changes
  `ProjectSettings/*.asset` or a Build Profile names each changed setting and its reason in its description.
- Project Auditor runs on every release candidate: built into the Editor from 6.4; on 6.3 through the Project
  Auditor package (`com.unity.project-auditor`, version unverified). The report is archived with the build.

HARD RULE: a Project Auditor finding that is not in the committed baseline blocks the release until it is
fixed or waived with a reason in [PROJECT_MAP.md](PROJECT_MAP.md).

```csharp
public sealed class ProjectSettingsTests
{
    // One entry per shipped target of {{PLATFORMS}}.
    private static readonly NamedBuildTarget[] s_shipped = { NamedBuildTarget.Standalone };

    [Test]
    public void EnterPlayMode_ReloadsSceneOnly()
    {
        Assert.IsTrue(EditorSettings.enterPlayModeOptionsEnabled);
        Assert.AreEqual(EnterPlayModeOptions.DisableDomainReload, EditorSettings.enterPlayModeOptions);
    }

    [Test]
    public void ShippedTargets_UseIl2CppWithMediumOrHighStripping()
    {
        foreach (NamedBuildTarget target in s_shipped)
        {
            Assert.AreEqual(ScriptingImplementation.IL2CPP, PlayerSettings.GetScriptingBackend(target));
            Assert.That(PlayerSettings.GetManagedStrippingLevel(target),
                Is.EqualTo(ManagedStrippingLevel.Medium).Or.EqualTo(ManagedStrippingLevel.High));
        }
    }
}
```

## Anti-patterns

- `m_EnterPlayModeOptionsEnabled: 0` or `m_EnterPlayModeOptions: 0` in `EditorSettings.asset` — set both to 1.
- `-exp.`, `-pre.` or `-preview` in `Packages/manifest.json` — pin the stream's released version.
- `"com.unity.netcode.gameobjects": "3.` with `m_EditorVersion: 6000.3` — NGO 2.13.x on the 6.3 stream.
- `m_EditorVersion: 6000.4`, `6000.5` or `6000.6` without a migration ticket — stay on 6000.3 LTS.
- `PlayerSettings.SetScriptingBackend(`, `SetManagedStrippingLevel(` or `SetIl2CppCodeGeneration(` in a build
  script — the value lives in the project settings or a Build Profile asset.
- `<assembly fullname="{{ROOT_NAMESPACE}}.` with `preserve="all"` — preserve the types that need it.
- Managed Stripping Level Disabled, Minimal or Low on an IL2CPP target — Medium or High.
- Cloud Diagnostics crash reporting left on beside Sentry or Backtrace — one crash reporter.

## Sources

- Unity Manual 6.3 — Configurable Enter Play Mode — https://docs.unity3d.com/6000.3/Documentation/Manual/configurable-enter-play-mode.html
- Unity Manual 6.6 — Configurable Enter Play Mode — https://docs.unity3d.com/6000.6/Documentation/Manual/configurable-enter-play-mode.html
- Unity Manual 6.3 — Scripting backends — https://docs.unity3d.com/6000.3/Documentation/Manual/scripting-backends.html
- Unity Manual 6.3 — Managed code stripping — https://docs.unity3d.com/6000.3/Documentation/Manual/managed-code-stripping.html
- Unity Script Reference — ManagedStrippingLevel — https://docs.unity3d.com/6000.3/Documentation/ScriptReference/ManagedStrippingLevel.html
- New in Unity 6.2 (IL2CPP option names) — https://docs.unity3d.com/6000.2/Documentation/Manual/WhatsNewUnity62.html
- New in Unity 6.4 (Project Auditor built in) — https://docs.unity3d.com/6000.4/Documentation/Manual/WhatsNewUnity64.html
- New in Unity 6.5 (Android API 26, BiRP deprecated) — https://docs.unity3d.com/6000.5/Documentation/Manual/WhatsNewUnity65.html
- Unity Manual 6.3 — Released packages — https://docs.unity3d.com/6000.3/Documentation/Manual/pack-safe.html
- Unity package registry (per-version `unity` floor) — https://packages.unity.com/com.unity.netcode.gameobjects
- Unity 6 release support model — https://unity.com/releases/unity-6/support
- Unity Cloud Diagnostics — https://docs.unity.com/en-us/cloud/developer-data/diagnostics

See also: [architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/version-control.md](standards/version-control.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[standards/csharp-style.md](standards/csharp-style.md) ·
[operations/ci-pipeline.md](operations/ci-pipeline.md)
