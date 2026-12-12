# Prefab conventions

Governs prefab assets and scene hierarchies: prefab-first scenes, root transform and pivots, nested prefabs
versus variants, the missing-reference gate, scene organizers and where runtime spawns live. Which scenes
exist and how they load: [architecture/scene-flow.md](architecture/scene-flow.md); asset naming and model
import: [standards/asset-pipeline.md](standards/asset-pipeline.md); pool contracts:
[standards/memory-and-pooling.md](standards/memory-and-pooling.md).

## 1. Scenes are built from prefab instances

HARD RULE: every GameObject saved in a scene under `Assets/_Project/Scenes/` is a prefab instance, an
organizer (§5) or on the allow list below — a GameObject assembled by hand in the scene is forbidden.

| Allowed without a prefab | Why |
|---|---|
| Organizers (§5), Transform only | structure, no behaviour |
| `Terrain` | terrain data is a per-scene asset |
| An object whose only component besides Transform is `LightProbeGroup`, `ReflectionProbe` or `NavMeshSurface` | its baked data belongs to that scene |

- Unpacking a prefab instance in a scene (Unpack, Unpack Completely) is forbidden: the copy stops receiving
  fixes to its prefab. Change the prefab, add a variant (§3) or override the instance instead.
- Instance overrides stay minimal: root position and rotation, uniform scale, the GameObject name, and fields
  that are per-instance by design (spawn id, patrol path, target reference). Any other override is applied to
  the prefab or a variant, or reverted, before merge; more than 5 of them on one instance fail §4
  (kit heuristic).
- A prefab asset references only its own children and other assets (prefabs, ScriptableObjects, materials);
  scene objects and services reach a spawned instance through `Initialize(...)`
  ([standards/unity-patterns.md](standards/unity-patterns.md)).

## 2. Root transform and pivots

| Item | Rule |
|---|---|
| Prefab asset root | position (0,0,0), rotation (0,0,0), scale (1,1,1) |
| Import size mistakes | fixed in the DCC tool or the model import settings ([standards/asset-pipeline.md](standards/asset-pipeline.md)); never compensated by a scaled root or child |
| Deliberate size variant (a giant enemy) | a variant (§3) that scales its visual child uniformly and sizes its colliders explicitly |
| Orientation | +Z is the prefab's forward and +Y is up, so `transform.forward` is the gameplay forward |
| Grounded objects (characters, props, furniture) | pivot bottom-centre: local y = 0 is the floor contact |
| Modular kit pieces (walls, floors, stairs) | the same corner in every piece of one kit; sizes are multiples of the kit grid (1 m default) |
| Hinged or rotating parts (doors, lids, levers) | pivot on the rotation axis |
| Projectiles, pickups, VFX | pivot at the visual centre |
| Mesh pivot wrong and not fixable at import | offset the mesh child inside the prefab; the root stays on the logical pivot |
| Scene instance scale | uniform only |

HARD RULE: a prefab asset root sits at position (0,0,0) with identity rotation and scale (1,1,1), and no
object that carries a collider has a non-uniform scale anywhere in its parent chain (`transform.lossyScale`).

## 3. Composition: nested prefab or variant

| Need | Use | Example |
|---|---|---|
| A thing built from reusable parts | nested prefab | a house = wall, door and window prefabs |
| The same thing with other presentation or parts | variant of one base | `Archer` → `ArcherElite` (other mesh, extra VFX child) |
| The same thing with other numbers only | one prefab + another definition asset | damage, speed, price in a `Def`/`Config` ([standards/scriptable-object-data.md](standards/scriptable-object-data.md)) |
| Different behaviour or structure | a new base prefab | — |

- Prefab nesting is at most 3 levels below the asset root; variant chains are at most 2 levels (base → variant
  → variant) (kit heuristics).
- A variant with more than 15 property overrides, or one that removes a component of its base, is promoted to
  a new base prefab (kit heuristic).
- A spawned prefab receives its definition from its factory through `Initialize(...)`; tuning numbers never
  live as prefab overrides.
- UI controls follow the same rule: one base per control, screens compose its variants
  ([standards/ui.md](standards/ui.md)).

## 4. Missing-reference gate

`PrefabValidationTests` (Edit Mode, `{{ROOT_NAMESPACE}}.Tests.EditMode`) loads every prefab under
`Assets/_Project` (`AssetDatabase.FindAssets("t:Prefab", new[] { "Assets/_Project" })`), opens every scene
under `Assets/_Project/Scenes` and fails on:

| Finding | Detection |
|---|---|
| Missing script | `GameObjectUtility.GetMonoBehavioursWithMissingScriptCount(go) > 0` |
| Broken reference (shown as "Missing") | an `ObjectReference` property with `objectReferenceValue == null` and `objectReferenceInstanceIDValue != 0` (6.3 API) |
| Unassigned reference | a null `[SerializeField]` object reference on a project component whose field lacks `[OptionalReference]` |
| Root transform | a prefab asset root that breaks §2 |
| Scene hygiene | a non-prefab object outside the §1 allow list, a scene root object that is not an organizer, a non-empty `_Dynamic` |
| Instance overrides | more than 5 overrides outside the §1 list on one instance |

HARD RULE: a prefab or scene that fails `PrefabValidationTests` fails CI; a missing script is fixed or removed
by hand in its source prefab — never stripped by a build step.

- `[OptionalReference]` is a field attribute in `{{ROOT_NAMESPACE}}.Core`; every other serialized reference is
  required and is also asserted in `Awake` ([standards/unity-patterns.md](standards/unity-patterns.md)).
- A prefab asset is validated once, in its own file; scene instances are checked for overrides only.
- The same checks run from the Editor menu `Tools/Validate/Prefabs and Scenes` before a commit that touches
  `.prefab` or `.unity` files; CI runs them with the Edit Mode suite
  ([development/testing.md](development/testing.md)).

## 5. Scene organizers and runtime spawns

A scene root holds only these organizers, in this order, each present only when the scene needs it:

| Organizer | Holds | Typical scene |
|---|---|---|
| `@System` | `GameBootstrap`, services, `SceneFlowService`, the `EventSystem`, each scene's `ISceneRoot` component | `S_Persistent`; the `ISceneRoot` component in every content scene |
| `Cameras` | camera rigs and virtual cameras | `S_Persistent`, area scenes |
| `Lights` | lights, light probe groups, reflection probes | `S_<Area>_Environment` |
| `World` | static geometry and modular kit pieces | `S_<Area>_Environment` |
| `Gameplay` | placed gameplay prefabs: spawn points, triggers, interactables | `S_<Area>_Gameplay` |
| `UI` | Canvas roots and UI Toolkit hosts | `S_UI`, `S_MainMenu`, `S_Persistent` (loading screen) |
| `_Dynamic` | runtime spawns and pools, one child per category (`_Dynamic/Projectiles`) | every scene that spawns |

- An organizer is an empty GameObject at identity transform with only a Transform: it never moves and never
  carries a component. Sub-groups go one level deep (`World/Buildings`) under the same rule.
- Factories and pools receive their `_Dynamic/<Category>` transform as a serialized reference and create each
  instance with `Instantiate(prefab, parent)` — parented at creation, never moved with `SetParent` afterwards.
- Instances are direct children of their category; a moving object is parented under another moving object
  only when it must follow it (a weapon in a hand) — every move of a parent updates all its children.

HARD RULE: `_Dynamic` has no children in a saved scene, and every runtime spawn is created directly under
`_Dynamic/<Category>` of the scene that owns it — never at a scene root or under a static organizer.

<!-- IF:unity.multiplayer -->
- Networked spawns follow the netcode's own spawn and parenting rules
  ([architecture/netcode-architecture.md](architecture/netcode-architecture.md)); `_Dynamic` holds local-only
  spawns (VFX, decals, world labels).
<!-- /IF -->
<!-- IF:unity.addressables -->
- A prefab that loads through Addressables is referenced by an `AssetReferenceGameObject` field; its factory
  or pool loads it once and instantiates from it
  ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->
- Prefab and scene merges use UnityYAMLMerge; branch ownership of prefabs and scenes:
  [standards/version-control.md](standards/version-control.md).

## Anti-patterns

- A hand-built scene object (no prefab link) or `PrefabUtility.UnpackPrefabInstance(` — make or edit a prefab.
- `transform.localScale =` on a prefab root, or a child scaled to fix an imported size — fix the import scale.
- `Instantiate(` followed by `.SetParent(` or `transform.parent =` — `Instantiate(prefab, parent)`.
- `Instantiate(_prefab)` without a parent in a factory or pool — `_Dynamic/<Category>`.
- `GameObject.Find("_Dynamic")` or `transform.Find(` for a spawn parent — a serialized reference.
- A variant that differs only in numbers — one prefab plus another `Def`/`Config`.
- `Base → Variant → Variant → Variant` — promote a new base.
- An organizer with a component, a non-identity transform or a script that moves it — a plain empty organizer.
- A non-uniform scale on a collider's parent chain — uniform scale, or collider sizes set on the prefab.

## Sources

- Unity Manual 6.3 — Smart Merge (UnityYAMLMerge) — https://docs.unity3d.com/6000.3/Documentation/Manual/SmartMerge.html
- Unity Scripting API — AssetPostprocessor — https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AssetPostprocessor.html
- Unity — Optimize your game performance for mobile, XR and the web (Unity 6 e-book) — https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6
- Unity — Optimize your game performance for consoles and PCs (Unity 6 e-book) — https://unity.com/resources/console-pc-game-performance-optimization-unity-6
- Unity — Level up your code with game programming patterns (factory, pool, flyweight) — https://unity.com/resources/level-up-your-code-with-game-programming-patterns
- Unity — Architect game code with ScriptableObjects — https://unity.com/how-to/architect-game-code-scriptable-objects
- gitattributes — Unity.gitattributes (prefab and scene merge driver) — https://github.com/gitattributes/gitattributes/blob/master/Unity.gitattributes

See also: [architecture/scene-flow.md](architecture/scene-flow.md) ·
[standards/asset-pipeline.md](standards/asset-pipeline.md) ·
[standards/scriptable-object-data.md](standards/scriptable-object-data.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[standards/unity-patterns.md](standards/unity-patterns.md) ·
[standards/version-control.md](standards/version-control.md)
