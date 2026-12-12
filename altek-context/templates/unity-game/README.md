# Unity game template (kit documentation — never emitted)

Template tree the orchestrator uses to generate a project-specific `ai-context/` rulebook for a **Unity game**
in C#: single-player or multiplayer, on PC/Steam, mobile, console or WebGL. This README documents the kit; it
is never copied into a generated repo.

## Baseline stack (pins verified 2026-09-28)

- **Editor:** Unity 6.3 LTS (`6000.3`, supported until Dec 2027); 6.4–6.6 are "Supported" updates, and a fact
  that needs a later stream is marked "(6.6)". C# 9 as Unity compiles it; IL2CPP players; domain reload off.
- **Presentation:** URP 17.3 (core package of 6000.3; HDRP and Built-in handled in IF blocks); UI Toolkit with
  runtime data binding or uGUI, decided per screen; Input System 1.20.
- **Architecture:** a plain C# Sim assembly (`noEngineReferences: true`), ScriptableObject content, one
  composition root in `{{ROOT_NAMESPACE}}.App`; no DI container by default (VContainer 1.19.0 once ≥ 2 criteria
  hold); `Awaitable` async (UniTask 2.5.11 only as a whole-project switch).
- **Quality:** Unity Test Framework 1.9.x (core since 6.2), Code Coverage 1.3.0, Performance Testing 3.6.0,
  Microsoft.Unity.Analyzers 1.27.0, Project Auditor; CI on GameCI (`unity-builder@v4`) or Unity Build Automation.
- **Conditional stacks:** Addressables 4.0.1, Localization 1.5.13, Entities 1.4 / Burst 1.8 / Collections 2.6,
  NGO 2.13.3 or FishNet 4.7.3R, Multiplayer Services 2.3.3, Steamworks.NET 2025.164.1.

## What the tree covers

- `architecture/`: layers and patterns, the Sim/View contract, DI, scene flow, folders, ECS decision, netcode.
- `standards/`: C# style, assemblies, Unity patterns and ban list, async, events, state machines, ScriptableObject
  data, assets, prefabs, Addressables, save, localization, UI, input, accessibility, performance budgets,
  memory, rendering, physics and animation, build size, project settings, version control.
- `multiplayer/` and `platforms/`: netcode selection, NGO, FishNet, Unity Gaming Services, dedicated server;
  Steam, mobile, console.
- `operations/` and `development/`: CI, versioning and release, crash reporting and privacy, live ops; agent
  contract, definition of done, testing, profiling.

## Mechanics

- **Assembly:** flat copy — no `core/`, no profiles; each template path is its generated path.
  [MANIFEST.md](MANIFEST.md) is the single source of file mapping and conditions; [INDEX.md](INDEX.md) and
  [PROJECT_MAP.md](PROJECT_MAP.md) are the generated-INDEX and fill-in map templates.
- **Conditions:** file-level MANIFEST rows on `unity.*` keys (multiplayer, netcode, dedicated server, UGS
  services, Steam, mobile, console, Addressables, Localization, UI system); block-level `IF:unity.…` blocks
  for render pipeline, UI system, DI container, DOTS, netcode and platform variants. Keys:
  [../../DISCOVERY.md](../../DISCOVERY.md); tokens: [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md).
- **Recorded, not conditional:** art style, VCS, determinism tier, Sim tick mode, reference devices and package
  pins are PROJECT_MAP records; the docs read them, and no file is emitted on them.

## Examples policy

Examples are copyable reference implementations, never a second home for rules: each rule they follow is owned
by an architecture or standards doc they link. [examples/feature-example.md](examples/feature-example.md) (always)
walks one crafting feature through every layer — the agent may swap crafting for one real feature of the game,
the shape stays; [examples/ui-toolkit-mvvm-screen.md](examples/ui-toolkit-mvvm-screen.md) (UI Toolkit or mixed)
and [examples/netcode-adapter.md](examples/netcode-adapter.md) (multiplayer) extend that slice.

## Changes from v2

Kit v3.0.0 replaced the Turkish v2 tree (27 files) with this English set: `{{ROOT_NAMESPACE}}` replaces the old
literal namespace and `HARD RULE:` the old rule prefix. `development/coding-style.md` merged into
`standards/csharp-style.md`; `networking/*` became `multiplayer/*` and `platforms/steam.md`;
`standards/physics-rules.md` became `standards/physics-and-animation.md`; `standards/state-machines.md` became
`standards/state-machines-and-behavior.md`; `standards/ui-standards.md` became `standards/ui.md`;
`standards/scene-and-prefab-conventions.md` split into `architecture/scene-flow.md` and
`standards/prefab-conventions.md`.
