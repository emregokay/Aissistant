# Physics and Animation

Governs PhysX time and physics settings, colliders, bodies and queries, the PhysX vs Unity Physics choice, and
Animator and skinned-mesh cost rules. The Sim tick contract and determinism tiers live in
[architecture/sim-view-separation.md](architecture/sim-view-separation.md); navigation agents and game-rule
state machines in [standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md).

## Physics and the Sim

| Sim tick mode ([PROJECT_MAP.md](PROJECT_MAP.md)) | Physics role | Rule |
|---|---|---|
| Update accumulator (default) | presentation: debris, ragdolls, props, camera | no Sim rule reads a PhysX result |
| `FixedUpdate` | rules consume PhysX results every step | results enter the Sim as values through a Sim-declared port |

- Outcomes (score, damage, a fall penalty) are decided in the Sim: a collision or trigger callback forwards an
  intent and changes no game state itself.
- The Sim never calls `Physics`; the queries it needs go through a Sim-declared port implemented in the View.

## Time settings

| Setting (`ProjectSettings/TimeManager.asset`) | Value | Rule |
|---|---|---|
| Fixed Timestep | 0.02 s (50 Hz, Unity default) | in `FixedUpdate` tick mode it is the Sim `dt`; in Update-accumulator mode low-end mobile may use 0.0333 s, set once at boot |
| Maximum Allowed Timestep | 0.3333 s (Unity default) | ≥ 2 × Fixed Timestep; ≤ 0.1 s on mobile; 0.25 s in `FixedUpdate` tick mode, matching `SimDriver`'s clamp (kit heuristic) |

- Unity runs at most Maximum Allowed Timestep / Fixed Timestep physics steps per frame (≈ 16 at the defaults)
  and drops the remaining time instead of spiralling.
- Both values change only in the asset, in a PR with a Profiler capture; no code assigns
  `Time.fixedDeltaTime` except the boot quality step above.
<!-- IF:unity.multiplayer -->
- Networked physics steps at the network tick: Fixed Timestep = 1 / tick rate (NGO asks for the same rate);
  FishNet prediction moves bodies through `PredictionRigidbody`; Netcode for Entities predicts in
  `PredictedFixedStepSimulationSystemGroup`. Tick rates:
  [multiplayer/netcode-selection.md](multiplayer/netcode-selection.md).
<!-- /IF -->

## Physics settings

| Setting (`ProjectSettings/DynamicsManager.asset`) | Value | Rule |
|---|---|---|
| Auto Sync Transforms | off | `Physics.SyncTransforms()` once before a query that must see transforms moved this frame |
| Reuse Collision Callbacks | on | copy the needed contact data out of `Collision`; never keep the instance |
| Default Solver / Solver Velocity Iterations | 6 / 1 | raise per body (`Rigidbody.solverIterations`), never globally |
| Layer Collision Matrix | only the pairs that must interact are ticked | a new layer adds its matrix row in the same PR |
| Enhanced Determinism | off | on only for determinism tier `same-binary`, with a deterministic actor insertion order |
| Broadphase Type | Sweep and Prune (default) | changed only with a Physics Profiler capture |

HARD RULE: `Physics.autoSyncTransforms` stays false, in the settings asset and in code.

## Colliders and bodies

- Dynamic bodies use primitive colliders (box, sphere, capsule) or compounds of them; `MeshCollider` is for
  static geometry, built from a simplified collision mesh.
- Props start asleep: a 3D body calls `Rigidbody.Sleep()` when spawned or enabled (3D has no inspector
  toggle); a `Rigidbody2D` uses Sleeping Mode = Start Asleep.
- Awake bodies are read from the Physics Profiler module (Active Dynamic Bodies, overlap counters) in every
  performance capture; the ceiling per scene set is recorded in PROJECT_MAP.md.
- Characters and NPCs move with `CharacterController` or `NavMeshAgent`
  ([standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md)), never by forces on a
  dynamic body.
- A body moves by forces or `MovePosition`/`MoveRotation` in `FixedUpdate`; writing `transform.position` on it
  teleports it and forces a transform sync. A collider that moves without a physics response is a kinematic
  body.
- Unity 6 member names only: `linearVelocity`, `linearDamping`, `angularDamping` — never `velocity`, `drag`,
  `angularDrag`.
- `RigidbodyInterpolation.Interpolate` only on bodies the camera follows; all others `None`.
- Continuous collision detection only on small, fast bodies that tunnel (projectiles); all others Discrete.

HARD RULE: no `MeshCollider` on a GameObject whose `Rigidbody` is non-kinematic — primitives or compounds.

## Queries

- Every multi-hit query uses its non-allocating form with a buffer allocated once per owner and sized to the
  measured maximum hits; single-hit `Physics.Raycast` does not allocate and stays allowed.
- Pass the narrowest layer mask, the shortest distance and `QueryTriggerInteraction.Ignore` unless triggers
  are the target; read only the returned count — hits are unordered: sort by `distance` when order matters.
- 2D uses the `Physics2D` overloads that take a `ContactFilter2D` and a results array or list.

```csharp
// {{ROOT_NAMESPACE}}.View — the buffer is sized once; the returned count bounds every loop
[SerializeField] private LayerMask _targetMask;
private readonly RaycastHit[] _hits = new RaycastHit[16];      // measured maximum hits

private int ScanAhead(Vector3 origin, Vector3 direction, float range) =>
    Physics.RaycastNonAlloc(origin, direction, _hits, range, _targetMask, QueryTriggerInteraction.Ignore);
```

HARD RULE: no allocating multi-hit query (`RaycastAll(`, `SphereCastAll(`, `OverlapSphere(`, `OverlapBox(`,
`OverlapCapsule(`) in project code — the `NonAlloc` forms with a reused buffer (UNT0028 is an error per
[standards/csharp-style.md](standards/csharp-style.md)).

## PhysX or Unity Physics

| Need | Engine | Details |
|---|---|---|
| GameObject project, determinism tier `none` | PhysX (built in) | this doc |
| Replays on one build and platform (tier `same-binary`) | PhysX + Enhanced Determinism | tier table in [architecture/sim-view-separation.md](architecture/sim-view-separation.md) |
| Rollback or prediction across x64 and ARM64 (tier `cross-platform`), or an ECS world | Unity Physics 1.4 — stateless, "completely deterministic" | [architecture/ecs-decision.md](architecture/ecs-decision.md) |
| Havok Physics | not used — the package is no longer supported (6.3) | — |

- The engine follows the determinism tier in PROJECT_MAP.md; switching engines is a tier change in its own PR.

## Animation

| Item | Value | Rule |
|---|---|---|
| `Animator.cullingMode` | `CullCompletely` for crowds and non-hero characters | root-motion characters are tested for off-screen drift first; hero or camera-critical ones use `CullUpdateTransforms` |
| `SkinnedMeshRenderer.updateWhenOffscreen` | false | the renderer's bounds are enlarged to the widest pose so it is never culled while visible |
| Parameters and states | `static readonly int` ids from `Animator.StringToHash` | string overloads are forbidden (UNT0041) |
| Root motion | off on Generic rigs that do not consume it | — |
| Humanoid tracks | Avatar Masks drop unused IK and finger tracks | — |
| Layers | an unused layer sits at weight 0 (skipped) | layers are never added or removed at runtime |
| Clips | no scale curves in gameplay clips; constant curves where a value never changes | — |

- Rig import (Optimize Game Objects, exposed bones, Rig None on static meshes) is set by the model Presets of
  [standards/asset-pipeline.md](standards/asset-pipeline.md).
- Distance bands that thin animation (base layer only, then culled) are the behaviour-LOD table of
  [standards/memory-and-pooling.md](standards/memory-and-pooling.md).
- The Animator presents Sim state and decides no game rule
  ([standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md)).

HARD RULE: Animator parameters and states are addressed only through cached hash ids — never `SetFloat("`,
`SetBool("`, `SetTrigger("`, `Play("` or `CrossFade("` with a string.

## Anti-patterns

- `Physics.autoSyncTransforms = true` — `Physics.SyncTransforms()` before the query that needs it.
- `Time.fixedDeltaTime =` outside the boot quality step — the TimeManager asset.
- `RaycastAll(`, `SphereCastAll(`, `OverlapSphere(`, `OverlapBox(` — the `NonAlloc` forms.
- `MeshCollider` on a prop with a dynamic `Rigidbody` — a primitive compound.
- `.velocity`, `.drag`, `.angularDrag` on a `Rigidbody` — `linearVelocity`, `linearDamping`, `angularDamping`.
- `transform.position =` on an object with a `Rigidbody` — `MovePosition` in `FixedUpdate`.
- A field of type `Collision` — copy the contact data inside the callback.
- Score, health or inventory changed in `OnCollisionEnter(` or `OnTriggerEnter(` — an intent to the Sim.
- `AnimatorCullingMode.AlwaysAnimate` on crowd characters — `CullCompletely`.
- `updateWhenOffscreen = true` — enlarged renderer bounds.
- `SetFloat("`, `SetBool("`, `SetTrigger("`, `Play("` — hashed ids.

## Sources

- Unity Manual 6.3 — Time settings: https://docs.unity3d.com/6000.3/Documentation/Manual/class-TimeManager.html
- Unity Manual 6.3 — Physics settings (Enhanced Determinism): https://docs.unity3d.com/6000.3/Documentation/Manual/class-PhysicsManager.html
- Unity Manual — Animator performance and optimization: https://docs.unity3d.com/6000.0/Documentation/Manual/MecanimPeformanceandOptimization.html
- Unity Physics 1.4 — Design philosophy: https://docs.unity3d.com/Packages/com.unity.physics@1.4/manual/design.html
- Unity — What's new in Unity 6000.3.0 (Havok Physics): https://unity.com/releases/editor/whats-new/6000.3.0
- Unity e-book — Optimize for mobile, XR and the web (Unity 6): https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6
- Microsoft.Unity.Analyzers rule index (UNT0028, UNT0041): https://github.com/microsoft/Microsoft.Unity.Analyzers/blob/main/doc/index.md

See also: [architecture/sim-view-separation.md](architecture/sim-view-separation.md) ·
[standards/state-machines-and-behavior.md](standards/state-machines-and-behavior.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[architecture/ecs-decision.md](architecture/ecs-decision.md) ·
[standards/performance-budgets.md](standards/performance-budgets.md)
