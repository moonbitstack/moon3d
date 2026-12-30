// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Renderer3D renders PBR and Toon scene on memory HAL and validates WGSL" {
  let mem = @memory.Backend::new()
  let device = @moonwgpu.Instance::new(backend=mem)
    .request_adapter()
    .request_device()
  let renderer = try! @moon3d.Renderer3D::new(device, 64, 48)
  let scene = @moon3d.new_scene()
  scene.materials.register(
    "red_pbr",
    @moon3d.pbr(albedo=@moonrgba.Color::rgb(220, 50, 40)),
  )
  scene.materials.register(
    "blue_toon",
    @moon3d.toon(albedo=@moonrgba.Color::rgb(50, 120, 240)),
  )

  ignore(
    scene.add_node(
      "near-cube",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, -2.0F),
      ),
      mesh=@moon3d.cube(size=1.0F),
      material_name="red_pbr",
    ),
  )
  ignore(
    scene.add_node(
      "far-sphere",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, -4.0F),
      ),
      mesh=@moon3d.uv_sphere(radius=1.5F, stacks=6, slices=12),
      material_name="blue_toon",
    ),
  )
  // Behind camera -> frustum culled
  ignore(
    scene.add_node(
      "behind-cube",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, 20.0F),
      ),
      mesh=@moon3d.cube(size=1.0F),
      material_name="red_pbr",
    ),
  )

  let cam = @moon3d.new_camera(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 2.0F),
    target=@moonmath.Vec3::new(0.0F, 0.0F, -4.0F),
    aspect=64.0F / 48.0F,
  )
  let lights = @moon3d.new_light_rig()
  let stats = try! renderer.render(scene, cam, lights)
  assert_eq(stats.draws, 2)
  assert_eq(stats.culled_nodes, 1)
  assert_true(stats.triangles > 20)

  let post = @moon3d.new_post_stack()
  post.push(@post.ToneMapPass::new())
  let img = try! renderer.readback_image(post~)
  assert_eq(img.width, 64)
  assert_eq(img.height, 48)

  let pbr_mod = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::wgsl(
      label="wgsl-pbr-check",
      source=@moon3d.mesh_pbr_wgsl,
    ),
  )
  assert_eq(pbr_mod.get_compilation_info().messages.length(), 0)
  let toon_mod = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::wgsl(
      label="wgsl-toon-check",
      source=@moon3d.mesh_toon_wgsl,
    ),
  )
  assert_eq(toon_mod.get_compilation_info().messages.length(), 0)
}

///|
test "RenderConfig resolves preset overrides via moonknob Merge" {
  let overrides = @moon3d.RenderConfig::merge(
    @moon3d.RenderConfig::preset(@moon3d.RenderPreset::Medium),
    shadow_size=4096,
    ao_enabled=true,
    tonemap=@post.ToneMapOperator::AgX,
  )
  let resolved = @moon3d.RenderConfig::from_preset(
    @moon3d.RenderPreset::Low,
    overrides~,
  )
  assert_eq(resolved.shadow_size, 4096)
  assert_true(resolved.ao_enabled)
  assert_eq(resolved.tonemap, @post.ToneMapOperator::AgX)
  assert_true(resolved.reversed_z)
}
