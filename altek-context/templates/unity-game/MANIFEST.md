# MANIFEST — unity-game template

Single source of file mapping and conditionality (format: META_RULES §9). Assembly = one flat copy with
no `core/` and no profiles: the template source path IS the generated path (`<dir>/x.md` →
`ai-context/<dir>/x.md`, [../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly). Rows are in generated
INDEX reading order; heading rows mark INDEX groups. `Condition` uses the `unity.*` keys of
[../../DISCOVERY.md](../../DISCOVERY.md); `always` = unconditional. Conditional docs with a false condition
are skipped entirely and never leave INDEX gaps.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| **— Architecture —** | | | |
| architecture/game-architecture.md | architecture/game-architecture.md | — | always |
| architecture/sim-view-separation.md | architecture/sim-view-separation.md | — | always |
| architecture/dependency-injection.md | architecture/dependency-injection.md | — | always |
| architecture/scene-flow.md | architecture/scene-flow.md | — | always |
| architecture/folder-structure.md | architecture/folder-structure.md | — | always |
| architecture/ecs-decision.md | architecture/ecs-decision.md | — | always |
| architecture/netcode-architecture.md | architecture/netcode-architecture.md | — | unity.multiplayer |
| **— Code standards —** | | | |
| standards/csharp-style.md | standards/csharp-style.md | — | always |
| standards/assemblies.md | standards/assemblies.md | — | always |
| standards/unity-patterns.md | standards/unity-patterns.md | — | always |
| standards/async.md | standards/async.md | — | always |
| standards/events-and-messaging.md | standards/events-and-messaging.md | — | always |
| standards/state-machines-and-behavior.md | standards/state-machines-and-behavior.md | — | always |
| **— Data & content —** | | | |
| standards/scriptable-object-data.md | standards/scriptable-object-data.md | — | always |
| standards/asset-pipeline.md | standards/asset-pipeline.md | — | always |
| standards/prefab-conventions.md | standards/prefab-conventions.md | — | always |
| standards/addressables-and-content.md | standards/addressables-and-content.md | — | unity.addressables |
| standards/save-system.md | standards/save-system.md | — | always |
| standards/localization.md | standards/localization.md | — | unity.localization |
| **— Presentation —** | | | |
| standards/ui.md | standards/ui.md | — | always |
| standards/input.md | standards/input.md | — | always |
| standards/accessibility.md | standards/accessibility.md | — | always |
| **— Performance & build —** | | | |
| standards/performance-budgets.md | standards/performance-budgets.md | — | always |
| standards/memory-and-pooling.md | standards/memory-and-pooling.md | — | always |
| standards/rendering-urp.md | standards/rendering-urp.md | — | always |
| standards/physics-and-animation.md | standards/physics-and-animation.md | — | always |
| standards/build-size-and-startup.md | standards/build-size-and-startup.md | — | always |
| standards/project-settings.md | standards/project-settings.md | — | always |
| **— Multiplayer & services —** | | | |
| multiplayer/netcode-selection.md | multiplayer/netcode-selection.md | — | unity.multiplayer |
| multiplayer/ngo-rules.md | multiplayer/ngo-rules.md | — | unity.netcode=ngo |
| multiplayer/fishnet-conventions.md | multiplayer/fishnet-conventions.md | — | unity.netcode=fishnet |
| multiplayer/services-ugs.md | multiplayer/services-ugs.md | — | unity.ugs.lobby or unity.ugs.relay or unity.ugs.vivox or unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy |
| multiplayer/dedicated-server-and-anticheat.md | multiplayer/dedicated-server-and-anticheat.md | — | unity.dedicated_server |
| **— Platforms —** | | | |
| platforms/steam.md | platforms/steam.md | — | unity.steam or unity.platform.steam |
| platforms/mobile.md | platforms/mobile.md | — | unity.platform.mobile |
| platforms/console-notes.md | platforms/console-notes.md | — | unity.platform.console |
| **— Operations —** | | | |
| standards/version-control.md | standards/version-control.md | — | always |
| operations/ci-pipeline.md | operations/ci-pipeline.md | — | always |
| operations/versioning-and-release.md | operations/versioning-and-release.md | — | always |
| operations/crash-telemetry-privacy.md | operations/crash-telemetry-privacy.md | — | always |
| operations/live-ops.md | operations/live-ops.md | — | unity.ugs.remote-config or unity.ugs.cloud-save or unity.ugs.analytics or unity.ugs.leaderboards or unity.ugs.economy |
| **— Development —** | | | |
| development/ai-rules.md | development/ai-rules.md | — | always |
| development/feature-checklist.md | development/feature-checklist.md | — | always |
| development/testing.md | development/testing.md | — | always |
| development/profiling-workflow.md | development/profiling-workflow.md | — | always |
| **— Examples —** | | | |
| examples/feature-example.md | examples/feature-example.md | — | always |
| examples/ui-toolkit-mvvm-screen.md | examples/ui-toolkit-mvvm-screen.md | — | unity.ui in (uitk, mixed) |
| examples/netcode-adapter.md | examples/netcode-adapter.md | — | unity.multiplayer |

Notes:

- Flat assembly: the Profile column is `—` on every row. Copy each row whose condition holds, resolve every
  `IF:unity.…` block, replace `{{ROOT_NAMESPACE}}` in asmdef names and code, and record
  `{{UNITY_VERSION}}`, `{{RENDER_PIPELINE}}` and `{{PLATFORMS}}` in `PROJECT_MAP.md`. C# only — no language
  blocks. The template has no template-only files.
- Key implications (DISCOVERY): `unity.netcode` and `unity.dedicated_server` are set only when
  `unity.multiplayer` is true, so a `unity.netcode=…` row always arrives with the `unity.multiplayer` rows.
  At most one library doc is emitted — `ngo-rules.md` or `fishnet-conventions.md`, which never link each
  other; `mirror`, `fusion`, `quantum` and `netcode-entities` get no library doc — netcode-selection's library
  rows and the IF blocks of netcode-architecture, ecs-decision, dedicated-server-and-anticheat and
  examples/netcode-adapter cover them.
- UGS has no bare `unity.ugs` key. `services-ugs.md` is the shared UGS base (any `unity.ugs.<service>`;
  Sessions/Hosting inside it sit in `IF:unity.ugs.lobby or unity.ugs.relay`, Vivox in `IF:unity.ugs.vivox`).
  `live-ops.md` needs a live-ops service (Remote Config, Cloud Save, Analytics, Leaderboards, Economy); a
  Lobby/Relay/Vivox-only project gets services-ugs without live-ops. `com.unity.services.multiplayer` sets
  `unity.ugs.lobby` and `unity.ugs.relay`; Matchmaker ships in it and has no key.
- Platforms: `platforms/steam.md` follows either Steam key (`unity.steam` = Steamworks present,
  `unity.platform.steam` = Steam build target); `unity.platform.mobile` → mobile.md,
  `unity.platform.console` → console-notes.md; `pc` and `webgl` have no platform doc (their rows live in the
  budget, size and settings docs).
- Always-emitted docs with block-level variants (never rows): `architecture/ecs-decision.md` (the
  GameObjects-vs-Entities table serves every project; DOTS-only sections in `IF:unity.dots`),
  `standards/rendering-urp.md` (URP sections in `IF:unity.render_pipeline=urp`, one HDRP/Built-in block),
  `standards/ui.md` and `examples/feature-example.md` (`unity.ui`), `architecture/dependency-injection.md`
  (`unity.di`), `standards/save-system.md` (cloud, Steam, console and multiplayer blocks),
  `development/feature-checklist.md` (multiplayer, UI, localization, mobile boxes).
- No `unity.art` or `unity.vcs` key exists: the art style ([asset-pipeline](standards/asset-pipeline.md)) and
  the VCS (Git + LFS default; the UVCS section of [version-control](standards/version-control.md) applies when
  `PROJECT_MAP.md` records UVCS) are PROJECT_MAP records — nothing is emitted conditionally on them.
- A link from a doc emitted under a weaker condition to a conditional row sits inside an IF block on one of
  the target row's keys, so pruning never leaves a dead link.
- `templates/unity-game/README.md` is kit documentation — never emitted.
