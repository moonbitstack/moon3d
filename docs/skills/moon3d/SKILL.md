---
name: moon3d
description: Build 3D scenes, cameras, PBR/Toon materials, cascaded lights, post-processing stacks, and GPU-rendered frames with moonbitstack/moon3d.
---

# moon3d Skill

Use `moonbitstack/moon3d` when rendering 3D meshes, managing hierarchical scenes with BVH culling/picking, or composing PBR/Toon shading and post-processing in MoonBit.

## Packages

- `moonbitstack/moon3d`: `Renderer3D`, `RenderStats`, `new_scene`, `new_camera`, `new_light_rig`, `new_post_stack`, `pbr`, `toon`, `cube`, `uv_sphere`, `plane`, `quad`.
- `moonbitstack/moon3d/camera`: `Camera`, `Projection`, `OrbitController`, `FirstPersonController`.
- `moonbitstack/moon3d/light`: `DirectionalLight`, `PointLight`, `SpotLight`, `AmbientLight`, `LightRig`, `compute_csm_splits`.
- `moonbitstack/moon3d/material`: open `Material` trait, `PbrMaterial`, `ToonMaterial`, `CustomMaterial`, `MaterialRegistry`.
- `moonbitstack/moon3d/scene`: `Scene`, `SceneNode`, `Mesh`, `Transform`, `SceneAsset`, open `SceneLoader`.
- `moonbitstack/moon3d/post`: open `PostPass` trait, `BloomPass`, `ToneMapPass`, `FxaaPass`, `PostStack`.

## Pattern

1. Create a `Scene` with `new_scene()`, register materials on `scene.materials`, and attach nodes with `scene.add_node(...)`.
2. Build a `Camera` (or `OrbitController` / `FirstPersonController`) and `LightRig`.
3. Create `Renderer3D::new(device, width, height)`, call `renderer.render(scene, cam, lights)`, and read back via `renderer.readback_rgba(post=Some(stack))` or `renderer.readback_image(post=Some(stack))`.
