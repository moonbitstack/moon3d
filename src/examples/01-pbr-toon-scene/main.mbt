// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn main {
  let backend = @memory.Backend::new()
  let device = @moonwgpu.Instance::new(backend~)
    .request_adapter()
    .request_device()
  let renderer = try! @moon3d.Renderer3D::new(device, 128, 96)

  let scene = @moon3d.new_scene()
  scene.materials.register(
    "copper",
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(215, 120, 75),
      metallic=0.85F,
      roughness=0.3F,
    ),
  )
  scene.materials.register(
    "sky_toon",
    @moon3d.toon(albedo=@moonrgba.Color::rgb(85, 165, 240), bands=3),
  )

  ignore(
    scene.add_node(
      "cube",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(-0.8F, 0.0F, 0.0F),
      ),
      mesh=Some(@moon3d.cube(size=1.2F)),
      material_name="copper",
    ),
  )
  ignore(
    scene.add_node(
      "sphere",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.9F, 0.0F, -1.0F),
      ),
      mesh=Some(@moon3d.uv_sphere(radius=0.9F)),
      material_name="sky_toon",
    ),
  )

  let cam = @moon3d.new_camera(
    position=@moonmath.Vec3::new(0.0F, 1.2F, 4.5F),
    target=@moonmath.Vec3::zero(),
    aspect=128.0F / 96.0F,
  )
  let lights = @light.LightRig::new()
  let stats = try! renderer.render(scene, cam, lights)
  println(
    "draws=\{stats.draws} tris=\{stats.triangles} culled=\{stats.culled_nodes}",
  )
}
