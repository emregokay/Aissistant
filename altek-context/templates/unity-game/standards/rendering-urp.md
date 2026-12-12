# Rendering (URP)

Governs the render pipeline choice, URP 17 settings, the draw-call reduction ladder, materials and shaders,
custom render passes and lighting data. Frame, batch and SetPass budgets live in
[standards/performance-budgets.md](standards/performance-budgets.md); texture formats and import settings in
[standards/asset-pipeline.md](standards/asset-pipeline.md).

## Pipeline choice

| Situation | Pipeline | Note |
|---|---|---|
| Any mobile, Steam Deck, VR, WebGPU, 2D or mixed platform set | URP 17 — 17.3 is the 6000.3 core package, never pinned separately | 2D projects use the URP 2D Renderer |
| PC and current consoles only, photoreal, ray tracing, volumetrics | HDRP | 3D only: no 2D Renderer, no mobile |
| Existing Built-in Render Pipeline (BiRP) project | migrate to URP | BiRP is deprecated in 6.5 and supported through the 6.7 LTS lifecycle |

- `{{RENDER_PIPELINE}}` records the choice in [PROJECT_MAP.md](PROJECT_MAP.md); pipeline assets and Volume
  profiles live in `Assets/Settings/` ([architecture/folder-structure.md](architecture/folder-structure.md)).
- A pipeline switch is its own PR with before/after captures, never a side effect of a feature.

HARD RULE: one render pipeline per project; no new Built-in Render Pipeline project, shader or pass.

<!-- IF:unity.render_pipeline=hdrp or unity.render_pipeline=builtin -->
- Not on URP: §URP settings and §Custom passes do not apply. HDRP applies §Draw-call ladder, §Materials and
  shaders and §Lighting; a BiRP project applies §Materials and shaders and carries a dated URP migration
  task that ends before the 6.7 LTS lifecycle does.
<!-- /IF -->

<!-- IF:unity.render_pipeline=urp -->
## URP settings

| Setting (asset) | Value | Rule |
|---|---|---|
| Rendering Path (Universal Renderer) | Forward+ | Forward on OpenGL ES targets; Deferred or Deferred+ (6.1+) only when a capture shows the light loop over the rendering row and MSAA is not needed |
| SRP Batcher (URP Asset) | on | never switched off |
| GPU Resident Drawer (URP Asset) | Instanced Drawing | only with every prerequisite in the HARD RULE below |
| BatchRendererGroup Variants (Graphics settings) | Keep All | required by the GPU Resident Drawer; builds take longer |
| Render Graph Compatibility Mode (Graphics settings) | off | the legacy path |
| GPU Occlusion (renderer) | on where the scene set has large occluders and many shared meshes | needs the GPU Resident Drawer and Render Graph |
| Upscaling Filter (URP Asset) | STP when Render Scale < 1 | Shader Model 5.0 compute, forces TAA, unsupported on OpenGL ES; FSR 1.0 needs SM 4.5 |
| Anti-aliasing | TAA or STP on PC and console; MSAA off there | MSAA never with a deferred path |
| Depth Priming | off with Deferred/Deferred+, with MSAA and on tile-based GPUs | — |
| Additional Lights Per Object Limit | untouched | Forward+ ignores it; its light limit is per camera |
| Soft Shadow Quality | Medium (5×5 tent) | High (7×7) on PC and console quality levels only |
| Dynamic Batching (URP Asset) | off | deprecated in 6.5 |

- The GPU Resident Drawer draws `MeshRenderer`s only; skinned meshes and particles take the normal path. It
  pays off in large scenes with many instances of one mesh (vegetation, modular kits): it stays on only with
  a capture showing fewer CPU render-thread ms.
- GPU occlusion tests bounding spheres against the previous and current frame's depth, so thin or elongated
  occludees are poorly represented: check culled counts in the Rendering Debugger and Rendering Statistics.
- The Render Graph Viewer (connects to player builds since 6.3) checks pass culling and resource lifetimes.

HARD RULE: the GPU Resident Drawer is on only together with SRP Batcher on, BatchRendererGroup Variants =
Keep All, Forward+ (Deferred+: unverified) and Render Graph with Compatibility Mode off, and only on targets
with compute shaders (never OpenGL ES).
<!-- /IF -->

## Draw-call ladder

Climb in order; each step lands with a Frame Debugger capture naming the batch breaks it removes.

| Step | Use for | Requirement | Limit |
|---|---|---|---|
| 1 · SRP Batcher | every renderer (default) | properties in `UnityPerMaterial` / `UnityPerDraw` CBUFFERs; no `MaterialPropertyBlock` | batches per shader variant |
| 2 · GPU Resident Drawer | many instances of the same mesh | settings above; `MeshRenderer` only | longer builds |
| 3 · GPU instancing | hundreds of copies of one mesh + material where SRP batching is bypassed on purpose | instancing-enabled shader; per-instance data through `MaterialPropertyBlock` arrays | no `SkinnedMeshRenderer` |
| 4 · Static batching | never-moving props sharing one material | Batching Static flag | 64,000 vertices per buffer |
| — Dynamic batching | never | — | deprecated in 6.5 (≤ 300 vertices, ≤ 900 attributes) |

- Geometry that never moves is Batching Static and, when lightmapped, Contribute GI.
- Frame Debugger attributes draw calls and batch breaks; RenderDoc is the tool for deeper GPU inspection.
- GPU-bound frames: lower Render Scale first (STP upscales on PC and console), then overdraw (Rendering
  Debugger overdraw view; transparent and particle layers first), then shader cost. Arm fragment budget:
  shader cores × clock × 0.8 ≥ pixels × fps × 2.5 (average overdraw).

## Materials and shaders

- The SRP Batcher groups draws by shader variant, so the variant count — not the material count — drives
  SetPass calls: the materials of one prop set share one shader and one keyword set.
- A new material needs a new texture set or a new shader — a dedicated material per prop is forbidden.
  Palette-atlas art uses one `M_<Set>_Palette` per prop set and varies colour by palette UV offset (texture
  spec: [standards/asset-pipeline.md](standards/asset-pipeline.md)); other per-object variation uses vertex
  colour or a second material.
- Shaders: URP Lit, Simple Lit, Unlit, Shader Graph or project HLSL — never a Built-in RP surface shader.
  Complex Lit falls back to forward in deferred paths.
- Hand-written HLSL declares every material property inside one `UnityPerMaterial` CBUFFER with the same
  layout in every pass; engine values arrive through URP's `UnityPerDraw` includes.

```hlsl
CBUFFER_START(UnityPerMaterial)          // every material property, same layout in every pass
    float4 _BaseMap_ST;
    half4  _BaseColor;
CBUFFER_END
TEXTURE2D(_BaseMap); SAMPLER(sampler_BaseMap);   // textures and samplers stay outside the CBUFFER
```

- Keywords: `shader_feature_local` for material toggles (variants no material uses are stripped);
  `multi_compile` only for keywords switched at runtime.
- Variants: Strict Shader Variant Matching on; stripping through Graphics settings and an `IPreprocessShaders`
  build step; CI fails above 5,000 compiled variants on mobile or 20,000 on PC and console † (Project Auditor
  reads the build log). The Unity e-book's URP Lit example alone is 482 variants (0.61 MB compressed, Metal).

† kit heuristic.

HARD RULE: every shader in the project reports "SRP Batcher: compatible" in its Inspector.

HARD RULE: `MaterialPropertyBlock` appears only on a GPU-instancing path chosen with a Profiler capture —
never on a renderer drawn by the SRP Batcher or the GPU Resident Drawer.

<!-- IF:unity.render_pipeline=urp -->
## Custom passes: Render Graph only

- A pass overrides `RecordRenderGraph` only, declares reads with `builder.UseTexture` and writes with
  `builder.SetRenderAttachment`, and renders in a `static` function that touches only its `PassData`.
- `builder.AllowPassCulling(false)` and unsafe passes carry a comment naming the reason.
- A `ScriptableRendererFeature` enqueues the pass; one pass per file, in the View assembly.

```csharp
// usings: UnityEngine, UnityEngine.Rendering, UnityEngine.Rendering.RenderGraphModule, .Rendering.Universal
public sealed class ScreenTintPass : ScriptableRenderPass
{
    private sealed class PassData { public Material Material; }
    private readonly Material _material;

    public ScreenTintPass(Material material) =>
        (_material, renderPassEvent) = (material, RenderPassEvent.BeforeRenderingPostProcessing);

    public override void RecordRenderGraph(RenderGraph renderGraph, ContextContainer frameData)
    {
        UniversalResourceData resources = frameData.Get<UniversalResourceData>();
        using IRasterRenderGraphBuilder builder =
            renderGraph.AddRasterRenderPass<PassData>("ScreenTint", out PassData data);
        data.Material = _material;
        builder.SetRenderAttachment(resources.activeColorTexture, 0, AccessFlags.Write);
        builder.SetRenderFunc(static (PassData d, RasterGraphContext ctx) =>
            ctx.cmd.DrawProcedural(Matrix4x4.identity, d.Material, 0, MeshTopology.Triangles, 3));
    }
}
```

HARD RULE: project passes never override `Execute(ScriptableRenderContext, ref RenderingData)`, call
`cmd.SetRenderTarget(` or depend on Compatibility Mode — Render Graph is the only supported URP pass API.
<!-- /IF -->

## Lighting

- Adaptive Probe Volumes replace Light Probe Groups in new scenes: one baking set per area scene set
  ([architecture/scene-flow.md](architecture/scene-flow.md)), lighting scenarios for lighting states (time of
  day), streaming for open worlds, sky occlusion where outdoor light changes at runtime.
- Static geometry is baked; lightmap UVs come from the model Preset
  ([standards/asset-pipeline.md](standards/asset-pipeline.md)).
<!-- IF:unity.addressables -->
- APV streaming data ships through the same remote path as Addressables content
  ([standards/addressables-and-content.md](standards/addressables-and-content.md)).
<!-- /IF -->

<!-- IF:unity.platform.mobile -->
## Mobile rendering

- Forward+ only when every device at the floor has compute shaders; otherwise Forward, and the GPU Resident
  Drawer stays off.
- MSAA 2× or 4× (resolved on tile), never above 4× without a capture, never with a deferred path.
- Depth Priming off; HDR off on the low-end quality level; STP picks its cheaper mobile filtering itself.
- Projects on 6.5+ turn on On-Tile Post Processing for tile-based GPUs.
- Device floors and thermal rules: [platforms/mobile.md](platforms/mobile.md).
<!-- /IF -->

## Anti-patterns

- `new MaterialPropertyBlock(` or `SetPropertyBlock(` on SRP-Batcher renderers — palette offset or a material.
- A shader property outside `CBUFFER_START(UnityPerMaterial)` — move it in; the Inspector must say compatible.
- A dedicated material per prop, or a material copied to change one colour — the prop-set material.
- `multi_compile` for a material toggle — `shader_feature_local`.
- Dynamic Batching ticked in a URP Asset — off.
- A Light Probe Group in a new scene — Adaptive Probe Volumes.
- `#pragma surface`, or both URP and HDRP in `Packages/manifest.json` — one scriptable render pipeline.
<!-- IF:unity.render_pipeline=urp -->
- GPU Resident Drawer on while BatchRendererGroup Variants ≠ Keep All — the full prerequisite set.
- `cmd.SetRenderTarget(` or `Execute(ScriptableRenderContext` in a render pass — `RecordRenderGraph`.
- `AllowPassCulling(false)` without a reason comment — let the graph cull, or state why.
<!-- /IF -->

## Sources

Unity Manual (URP) — [GPU Resident Drawer](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/gpu-resident-drawer.html) · [GPU occlusion culling](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/gpu-culling.html) · [Render graph system](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/render-graph.html) · [Write a render graph pass](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/render-graph-write-render-pass.html) ·
[Forward and Forward+](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/rendering/forward-rendering-paths.html) · [STP](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/stp/stp-upscaler.html) · [Adaptive Probe Volumes](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/probevolumes.html) · [URP Asset](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/universalrp-asset.html).
Unity Manual — [SRP Batcher](https://docs.unity3d.com/6000.0/Documentation/Manual/SRPBatcher.html) · [Draw call batching](https://docs.unity3d.com/6000.0/Documentation/Manual/DrawCallBatching.html) · [GPU instancing](https://docs.unity3d.com/6000.0/Documentation/Manual/GPUInstancing.html) ·
[Choose a render pipeline (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/choose-a-render-pipeline.html) · [Shader variant stripping (6.3)](https://docs.unity3d.com/6000.3/Documentation/Manual/shader-variant-stripping.html) · [What's new in Unity 6.5](https://docs.unity3d.com/6000.5/Documentation/Manual/WhatsNewUnity65.html).
Unity e-book — [Optimize for mobile, XR and the web (Unity 6)](https://unity.com/resources/mobile-xr-web-game-performance-optimization-unity-6).

See also: [standards/performance-budgets.md](standards/performance-budgets.md) ·
[standards/memory-and-pooling.md](standards/memory-and-pooling.md) ·
[development/profiling-workflow.md](development/profiling-workflow.md) ·
[architecture/scene-flow.md](architecture/scene-flow.md)
