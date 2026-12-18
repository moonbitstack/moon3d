<img src="docs/assets/logo.svg" width="88" height="88" alt="moon3d emblem">

# A 3D Scene Graph and GPU Renderer for MoonBit.

<p align="right"><sub>moon3d</sub></p>

<p>
  <a href="https://moonbitstack.github.io/moon3d/"><b>Home</b></a> ·
  <a href="https://moonbitstack.github.io/moon3d/guide.html"><b>Guide</b></a> ·
  <a href="https://moonbitstack.github.io/moon3d/api.html"><b>API reference</b></a> ·
  <a href="https://mooncakes.io/docs/moonbitstack/moon3d"><b>mooncakes</b></a> ·
  <a href="https://moonbitstack.github.io/moon3d/showcase.html"><b>Live showcase</b></a>
</p>

`moon3d` is a compact rendering layer for MoonBit. It owns the scene: a
parented scene graph with bounding-volume culling and ray picking, perspective
and orthographic cameras with orbit and first-person controllers, open
materials (metallic-roughness PBR, cel-shaded Toon, custom closures), a light
rig with cascaded shadow splits, an ordered post-processing stack, and glTF
scene assembly on top of `moongltf`. The GPU path runs on `moonwgpu` across
`wasm`, `wasm-gc`, `js` and `native`, and exports a `moonsurf.Pass3D` for
compositors and plots.

## Quick start

Add the module, then register materials, place meshes, choose a camera and a
light rig, and render through the device you already hold:

```mbt
///|
fn demo(device : @moonwgpu.Device) -> Unit {
  let renderer = try! @moon3d.Renderer3D::new(device, 64, 48)

  let scene = @moon3d.new_scene()
  scene.materials.register("gold", @moon3d.pbr(metallic=0.4F, roughness=0.22F))
  scene.materials.register("cel", @moon3d.toon(bands=3))

  ignore(
    scene.add_node(
      "cube",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, -2.0F),
      ),
      mesh=@moon3d.cube(size=1.2F),
      material_name="gold",
    ),
  )

  let cam = @moon3d.new_camera(
    position=@moonmath.Vec3::new(0.0F, 0.5F, 3.0F),
    target=@moonmath.Vec3::new(0.0F, 0.0F, -2.0F),
    aspect=64.0F / 48.0F,
  )
  let stats = try! renderer.render(scene, cam, @moon3d.new_light_rig())
  ignore(stats)
}
```

## Packages

| Package | What it holds |
| :-- | :-- |
| `moonbitstack/moon3d` | `Renderer3D`, `RenderStats`, `new_scene`, `new_camera`, `new_light_rig`, `new_post_stack`, `pbr`, `toon`, `cube`, `uv_sphere`, `plane`, `quad`, and the WGSL shader sources. |
| `moonbitstack/moon3d/camera` | `Camera`, `Projection` (`Perspective` / `Orthographic`), `OrbitController`, `FirstPersonController`, frustum extraction and `screen_ray`. |
| `moonbitstack/moon3d/scene` | `Scene`, `SceneNode`, `Transform` (TRS), `Mesh` (`cube`, `plane`, `quad`, `uv_sphere`), `Vertex3D`, BVH frustum culling, ray picking, `to_pass3d`, and the open `SceneLoader` seam with `GltfSceneLoader`. |
| `moonbitstack/moon3d/material` | The open `Material` trait, `PbrMaterial`, `ToonMaterial`, `CustomMaterial`, `MaterialRegistry`, `evaluate_pbr` and `evaluate_toon`. |
| `moonbitstack/moon3d/light` | `LightRig`, `AmbientLight`, `DirectionalLight`, `PointLight`, `SpotLight`, `CascadeSplit`, and `compute_csm_splits`. |
| `moonbitstack/moon3d/post` | The open `PostPass` trait, `BloomPass`, `ToneMapPass` (`Reinhard` / `AcesFilmic`), `FxaaPass`, and `PostStack`. |
| `moonbitstack/moon3d/laws` | Formally proved invariants for Toon band clamping, cascade far planes, cull counts and viewport dimensions. |

## How it fits together

- **Scene graph.** Nodes carry a name, an optional parent, a local TRS transform
  and an optional mesh and material name. `Scene::visible_nodes` builds a `Bvh3`
  over world bounds and returns only nodes inside the camera frustum;
  `Scene::pick_ray` walks the same tree for nearest-first picking.
- **Cameras.** Perspective cameras take a vertical field of view, orthographic
  cameras a half height; both map depth to 0–1 for WebGPU. `OrbitController`
  handles turntables, `FirstPersonController` fly-throughs.
- **Materials.** `Material` reports a kind name, a base colour, a shade for
  four direction vectors and a packed uniform block. PBR is
  metallic-roughness with emissive and ambient occlusion; Toon quantises the
  diffuse ramp into bands and adds a rim highlight; `CustomMaterial` takes a
  MoonBit closure. `MaterialRegistry` binds names to materials.
- **Lights.** A `LightRig` holds ambient, directional, point and spot lights.
  Point and spot lights use windowed attenuation; `compute_csm_splits` turns a
  near/far range into stable cascaded split planes and per-split light
  view-projection matrices.
- **Post-processing.** `PostStack` runs passes in order over a packed RGBA8
  buffer: separable bloom, exposure plus ACES filmic or Reinhard tone mapping,
  and FXAA.
- **Renderer.** `Renderer3D` builds offscreen colour and `Depth32float` targets,
  compiles SPIR-V shaders on native Vulkan and WGSL on the other targets,
  frustum-culls, draws with depth testing, and reads the frame back as RGBA
  bytes or a `moonimage.Image` after the post stack.

## Guide, API and examples

The progressive guide at
[moonbitstack.github.io/moon3d/guide.html](https://moonbitstack.github.io/moon3d/guide.html)
walks from a single cube to cascades and post-processing, with real outputs.
The generated reference lives at
[moonbitstack.github.io/moon3d/api.html](https://moonbitstack.github.io/moon3d/api.html),
and the live browser workbench at
[moonbitstack.github.io/moon3d/showcase.html](https://moonbitstack.github.io/moon3d/showcase.html)
is driven by this library compiled to JavaScript and presented through a
full-resolution WebGL2 stage (the in-library CPU rasteriser takes over where
WebGL2 is unavailable).

```text
moon run src/examples/01-pbr-toon-scene   # PBR + Toon frame on the in-memory device
moon run src/examples/02-post-and-csm     # cascades, bloom, tone map and FXAA read-back
```

## Conformance

- **Formal laws.** `moon prove src/laws` discharges every invariant with Z3 on
  each Linux CI run.
- **Hardware depth path.** With `MOON3D_VULKAN_LIVE=1` on Mesa `lavapipe`,
  `moon3d_vulkan_test.mbt` renders a near PBR cube in front of a farther Toon
  sphere and checks depth occlusion, cel bands and clear colour from real
  Vulkan pixels. The same suite also covers the memory device pipeline, WGSL
  module validation and shader compilation.
- **Reference material.** glTF scene assembly is validated against
  `moongltf` output in `src/scene/gltf_test.mbt`.

## License

Apache-2.0. See `LICENSE`.
