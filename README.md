# moon3d

3D scene graph, camera controllers, PBR and Toon materials, cascaded lighting, post-processing, and hardware-depth-tested GPU renderer for MoonBit.

## Quick start

```moonbit
///|
fn demo(device : @moonwgpu.Device) -> Unit {
  let renderer = try! @moon3d.Renderer3D::new(device, 64, 48)

  let scene = @moon3d.new_scene()
  scene.materials.register("gold", @moon3d.pbr(metallic=0.9F, roughness=0.25F))
  scene.materials.register("cel", @moon3d.toon(bands=3))

  ignore(
    scene.add_node(
      "cube",
      transform=@scene.Transform::from_translation(@moonmath.Vec3::new(0.0F, 0.0F, -2.0F)),
      mesh=Some(@moon3d.cube(size=1.2F)),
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

## Architecture

- `camera`: `Camera`, `Projection` (`Perspective` / `Orthographic`), `OrbitController`, `FirstPersonController`, frustum extraction, and `screen_ray`.
- `light`: `DirectionalLight`, `PointLight`, `SpotLight`, `AmbientLight`, `LightRig`, and `compute_csm_splits`.
- `material`: open `Material` trait, `PbrMaterial`, `ToonMaterial`, `CustomMaterial`, and `MaterialRegistry`.
- `scene`: `Mesh` (`cube`, `plane`, `quad`, `uv_sphere`), `Transform`, `Scene` with `@moonmath/spatial.Bvh3` frustum culling & ray picking, `to_pass3d`, and open `SceneLoader` glTF seam.
- `post`: open `PostPass` trait, `BloomPass`, `ToneMapPass` (`Reinhard` / `AcesFilmic`), `FxaaPass`, and `PostStack`.
- `laws`: `moon prove` formal invariants (`clamp_toon_bands`, `next_cascade_far`, `cull_count_bound`, `safe_viewport_dim`).
- `moon3d` (root): `Renderer3D` targeting `moonwgpu` (`Depth32float` depth testing, SPIR-V shaders on native Vulkan, WGSL on non-native targets).

## Conformance

- **Formal proofs (`moon prove src/laws`)**: verified with Z3 on every Linux CI run and conformance job.
- **Live Vulkan conformance (`MOON3D_VULKAN_LIVE=1`)**: `moon3d_vulkan_test.mbt` renders a near red `PbrMaterial` cube in front of a larger far blue `ToonMaterial` sphere on Mesa `lavapipe` and verifies hardware depth occlusion, Toon shading, and background clear pixels.
