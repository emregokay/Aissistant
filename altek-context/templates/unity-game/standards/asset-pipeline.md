# Asset Pipeline

Governs how art and audio enter the project: names, subfolders, import Presets and their enforcement, model,
texture and audio import settings, and per-asset budgets. Folder roots and the source-art rule live in
[architecture/folder-structure.md](architecture/folder-structure.md), runtime material and shader rules in
[standards/rendering-urp.md](standards/rendering-urp.md), LFS routing in
[standards/version-control.md](standards/version-control.md).

## Names

Pattern: `<Prefix>_<Name>[_<Descriptor>][_<Variant>][_<MapSuffix>]` — PascalCase segments of ASCII letters
and digits, no spaces; variants are two digits (`_01`, `_02`).

| Prefix | Asset | Example |
|---|---|---|
| `T_` | texture | `T_Crate_Wood_BC` |
| `M_` | material | `M_Props_Palette` |
| `SM_` · `SK_` | static mesh · skinned mesh (FBX) | `SM_Crate_01` · `SK_Guard` |
| `AN_` · `AC_` | animation clip · Animator Controller | `AN_Guard_Walk` · `AC_Guard` |
| `P_` | prefab | `P_Crate_01` |
| `A_` · `MIX_` | audio clip · Audio Mixer | `A_UI_Click` · `MIX_Main` |
| `UI_` | UI sprite, atlas or font asset | `UI_Icon_Coin` |
| `S_` | scene (set list in [architecture/scene-flow.md](architecture/scene-flow.md)) | `S_Persistent` |

| Map suffix | Content | Colour space |
|---|---|---|
| `_BC` · `_E` | base colour (alpha when used) · emissive | sRGB |
| `_N` | normal map (Texture Type: Normal map) | linear |
| `_MS` | metallic in R, smoothness in A — the URP Lit layout | linear |
| `_AO` · `_M` | ambient occlusion · mask | linear |
| `_ORM` | occlusion, roughness, metallic in R, G, B — only for Shader Graph materials that unpack it | linear |

- A new prefix or suffix enters these tables before its first asset. ScriptableObject asset names follow
  [standards/scriptable-object-data.md](standards/scriptable-object-data.md).

HARD RULE: every asset name (file name without extension) under `Assets/_Project/Art/`, `Audio/`, `UI/` and
`Prefabs/` matches `^[A-Z]{1,3}_[A-Z0-9][A-Za-z0-9]*(_[A-Z0-9][A-Za-z0-9]*)*$` with a prefix from the table;
the `AssetNamingTests` EditMode test fails on the first mismatch.

## Subfolders

| Folder | Holds | Preset |
|---|---|---|
| `Art/<Set>/` | meshes, textures and materials of one content set together — no `Textures/` or `Models/` type folders inside | by prefix and suffix (below) |
| `Art/MaterialLibrary/` | materials shared by ≥ 2 sets | — |
| `Audio/SFX/` · `Audio/VO/` · `Audio/Music/` · `Audio/Ambience/` | clips by use | `AudioSFX` · `AudioVoice` · `AudioMusic` · `AudioMusic` |
| `UI/Sprites/` · `UI/Fonts/` | UI textures and font assets | `TextureUI` · — |

## Presets and enforcement

| Preset (`Assets/_Project/Presets/`) | Applies to | Key settings |
|---|---|---|
| `TextureColor` | `_BC`, `_E` | sRGB on, mipmaps on, Mipmap Streaming on |
| `TextureData` | `_MS`, `_AO`, `_M`, `_ORM` | sRGB off, mipmaps on, Mipmap Streaming on |
| `TextureNormal` | `_N` | Texture Type Normal map, mipmaps on |
| `TextureUI` | `UI/` | Texture Type Sprite (2D and UI), mipmaps off |
| `TexturePalette` | `T_<Set>_Palette` | Point filter, mipmaps off, sRGB on, highest-quality block format |
| `ModelStatic` | `SM_` | Rig None, Import Animation off, Read/Write off, Mesh Compression on |
| `ModelSkinned` | `SK_` | Optimize Game Objects on; only the bones the View uses are exposed |
| `AudioSFX` · `AudioVoice` · `AudioMusic` | `Audio/` subfolders | the audio matrix below |

- Each Preset is a Preset Manager default with a folder filter (first import); an `AssetPostprocessor` in the
  `{{ROOT_NAMESPACE}}.Editor` assembly re-applies the Preset picked by folder, prefix and suffix on every
  import, so an Inspector edit reverts on the next reimport.
- A justified deviation is a new named Preset plus its rule line (`TextureColor_Hero4096`), never an
  Inspector tweak. Any rule or Preset change bumps `GetVersion()`, which reimports the affected assets.

```csharp
// Assets/_Project/Scripts/Editor/Import/ImportRules.cs
// usings: UnityEditor, UnityEditor.Presets, UnityEngine
// ImportRuleTable (same folder) maps folder + prefix + suffix to a Preset and validates names.
public sealed class ImportRules : AssetPostprocessor
{
    private const uint k_RulesVersion = 1;                  // bump on every rule or Preset change
    public override uint GetVersion() => k_RulesVersion;

    private void OnPreprocessTexture() => Apply(ImportRuleTable.TexturePreset(assetPath));
    private void OnPreprocessModel() => Apply(ImportRuleTable.ModelPreset(assetPath));
    private void OnPreprocessAudio() => Apply(ImportRuleTable.AudioPreset(assetPath));

    private void OnPostprocessModel(GameObject root)
    {
        if (root.transform.localScale != Vector3.one) { Debug.LogWarning($"ASSET_SCALE_INVALID {assetPath}"); }
    }

    private void Apply(Preset preset)
    {
        if (!ImportRuleTable.IsValidName(assetPath)) { Debug.LogWarning($"ASSET_NAME_INVALID {assetPath}"); }
        if (preset == null || !preset.ApplyTo(assetImporter))
        {
            Debug.LogWarning($"ASSET_PRESET_MISSING {assetPath}");
        }
    }
}
```

HARD RULE: import settings come only from Presets applied by the postprocessor; no importer setting is tuned
by hand in the Inspector.

## Models

- Only `.fbx` exports enter `Assets/`; sources stay in `art-source/`
  ([architecture/folder-structure.md](architecture/folder-structure.md)).
- Export in metric units, 1 unit = 1 m, all transforms applied (Blender: Unit Scale 1.0, Apply All
  Transforms). The imported root is scale (1,1,1) at true size; a model that needs Scale Factor 100 or 0.01
  is re-exported, never corrected in Unity
  ([standards/prefab-conventions.md](standards/prefab-conventions.md) owns prefab roots).
- Read/Write off unless code reads the mesh on the CPU; Import Cameras and Import Lights off.
- Generate Lightmap UVs only on models that are lightmapped.

## Textures

| Platform | RGB | RGBA | HDR | Fallback |
|---|---|---|---|---|
| Windows, macOS, Linux | DXT1 (BC1) | BC7 (DXT5 when compression time matters) | BC6H | DXT5 on DX10-class GPUs |
| iOS, tvOS | ASTC | ASTC | ASTC HDR | ETC2 |
| Android | ASTC | ASTC | ASTC HDR (Vulkan only) | ETC2 |

- ASTC block size by use: UI and text 4×4, albedo 6×6 (the mobile default), masks and noise 8×8 to 12×12.
- No PVRTC override exists (the PVRTC compressor is removed in 6.4).
- Mipmaps on for every world texture, off for UI and the palette; Mipmap Streaming on for 3D textures.
- Read/Write off unless code reads the pixels.

HARD RULE: no texture ships uncompressed (RGBA32, RGB24) or with sRGB on a data map (`_N`, `_MS`, `_AO`, `_M`,
`_ORM`).

## Art style

[PROJECT_MAP.md](PROJECT_MAP.md) records one art style: `pbr` (default), `palette-atlas` or `sprite-2d`.

| Style | Rules |
|---|---|
| `pbr` | map suffixes and Presets above; one texture set per material |
| `palette-atlas` | one `T_<Set>_Palette` ≤ 256 × 256 † of flat colour cells or gradient strips, one row per material family (layout recorded in PROJECT_MAP.md), used by one `M_<Set>_Palette`; props UV-map into cells; exception materials (glass, emissive) are named and listed in PROJECT_MAP.md |
| `sprite-2d` | Sprite Atlas V2 per screen or level group; Pixels Per Unit fixed project-wide (default 100) |

## Audio

| Clip | Format | Load type | Extra |
|---|---|---|---|
| SFX < 1 s | PCM | Decompress On Load | Force To Mono when 3D-positioned |
| Repeated noisy SFX | ADPCM (3.5:1) | Decompress On Load | Force To Mono when 3D-positioned |
| Voice, mid-length clips | Vorbis | Compressed In Memory | Load In Background |
| Music, ambience (≥ 10 s †) | Vorbis | Streaming | ≈ 200 KB overhead per streamed clip |

- Audio enters as WAV and Unity compresses on import; an MP3 or pre-encoded Vorbis source is re-exported.
- Rarely played clips turn Preload Audio Data off.

## Budgets

| Budget | PC / console | Mobile | Enforced by |
|---|---|---|---|
| Texture Max Size | 2048; hero assets 4096 through a `_Hero4096` Preset | 1024; hero 2048 | Presets |
| SFX sample rate | source rate | ≤ 22,050 Hz | `AudioSFX` override |
| Real / virtual voices (Project Settings › Audio) | 32 / 512 † | 24 / 256 † | Audio settings |
| DSP Buffer Size | Good Latency | Best Performance | Audio settings |
| Streams playing at once | ≤ 2 (music + ambience) † | ≤ 2 † | `IAudioService` |

† kit heuristic. The texture-memory share is in
[standards/memory-and-pooling.md](standards/memory-and-pooling.md); build size and the Build Report gate in
[standards/build-size-and-startup.md](standards/build-size-and-startup.md).

## Anti-patterns

- An importer setting changed in the Inspector with no Preset behind it — named Preset plus rule line.
- `TextureImporterFormat.RGBA32`, `RGB24` or `TextureImporterCompression.Uncompressed` — the format matrix.
- `sRGBTexture = true` on a `_N`, `_MS`, `_AO`, `_M` or `_ORM` map — `TextureData` or `TextureNormal`.
- A PVRTC platform override — ASTC with ETC2 fallback.
- `isReadable = true` with no code that reads the data — off.
- A model imported at scale 100 or 0.01, or `globalScale` ≠ 1 — re-export at 1 unit = 1 m.
- `DecompressOnLoad` on music or long Vorbis clips (≈ 10× memory) — Streaming.
- Streaming on a sub-second SFX — Decompress On Load.
- `New Material`, `crate final2.fbx` or any name with spaces, non-ASCII characters or no prefix — the pattern.
- A rule edit in `ImportRules` without a `GetVersion()` bump — bump it in the same commit.

## Sources

- Unity Manual — Presets: https://docs.unity3d.com/6000.0/Documentation/Manual/Presets.html
- Unity Scripting API — AssetPostprocessor: https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AssetPostprocessor.html
- Unity Manual — Choose a GPU texture format by platform: https://docs.unity3d.com/6000.0/Documentation/Manual/texture-choose-format-by-platform.html
- Unity Manual — Audio Clip import settings: https://docs.unity3d.com/6000.0/Documentation/Manual/class-AudioClip.html
- Unity Manual 6.3 — Audio Manager reference: https://docs.unity3d.com/6000.3/Documentation/Manual/class-AudioManager.html
- Unity Manual — Reducing the file size of your build: https://docs.unity3d.com/6000.0/Documentation/Manual/ReducingFilesize.html
- Unity — What's new in Unity 6000.4.0 (PVRTC removed): https://unity.com/releases/editor/whats-new/6000.4.0
- Unity e-book — Optimize for mobile, XR and the web (Unity 6): https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6

See also: [architecture/folder-structure.md](architecture/folder-structure.md) ·
[standards/rendering-urp.md](standards/rendering-urp.md) ·
[standards/version-control.md](standards/version-control.md) ·
[standards/build-size-and-startup.md](standards/build-size-and-startup.md) ·
[standards/prefab-conventions.md](standards/prefab-conventions.md)
