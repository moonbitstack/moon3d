// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn px(
  rgba : Bytes,
  width : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let i = (y * width + x) * 4
  (
    rgba[i].to_int(),
    rgba[i + 1].to_int(),
    rgba[i + 2].to_int(),
    rgba[i + 3].to_int(),
  )
}

///|
test "Renderer3D live Vulkan depth occlusion and PBR+Toon shading" {
  let live = @env.get_env_var("MOON3D_VULKAN_LIVE") is Some(_)
  let vk = @vulkan.open()
  if !vk.available() {
    if live {
      abort(
        "MOON3D_VULKAN_LIVE is set but Vulkan is unavailable: " + vk.reason(),
      )
    }
    return
  }
  let device = @moonwgpu.Instance::new(backend=vk)
    .request_adapter()
    .request_device()
  let renderer = try! @moon3d.Renderer3D::new(device, 64, 64)

  let scene = @moon3d.new_scene()
  scene.materials.register(
    "red_pbr",
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(225, 45, 45),
      metallic=0.1F,
      roughness=0.5F,
    ),
  )
  scene.materials.register(
    "blue_toon",
    @moon3d.toon(albedo=@moonrgba.Color::rgb(45, 95, 235), bands=3),
  )

  // Near red cube added FIRST, far larger blue sphere added SECOND.
  // Hardware depth testing must keep the red cube in front at the centre.
  ignore(
    scene.add_node(
      "near-red-cube",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, -2.5F),
      ),
      mesh=Some(@moon3d.cube(size=1.2F)),
      material_name="red_pbr",
    ),
  )
  ignore(
    scene.add_node(
      "far-blue-sphere",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, -5.0F),
      ),
      mesh=Some(@moon3d.uv_sphere(radius=2.2F, stacks=10, slices=20)),
      material_name="blue_toon",
    ),
  )

  let cam = @moon3d.new_camera(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 2.0F),
    target=@moonmath.Vec3::new(0.0F, 0.0F, -4.0F),
    aspect=1.0F,
  )
  let lights = @light.LightRig::new(
    ambient=@light.AmbientLight::new(intensity=0.25F),
    directional=[
      @light.DirectionalLight::new(
        direction=@moonmath.Vec3::new(-0.2F, -0.3F, -1.0F),
        intensity=1.6F,
      ),
    ],
  )

  let stats = try! renderer.render(
    scene,
    cam,
    lights,
    clear_color=@moonrgba.Color::rgb(12, 16, 24),
  )
  assert_eq(stats.draws, 2)
  let rgba = try! renderer.readback_rgba()
  assert_eq(rgba.length(), 64 * 64 * 4)

  let (cr, _cg, cb, ca) = px(rgba, 64, 32, 32)
  assert_eq(ca, 255)
  assert_true(cr > cb + 40)

  let mut saw_blue_toon = false
  for x in 10..<24 {
    let (r, _g, b, _a) = px(rgba, 64, x, 32)
    if b > r + 40 {
      saw_blue_toon = true
      break
    }
  }
  assert_true(saw_blue_toon)

  let (bg_r, bg_g, bg_b, _bg_a) = px(rgba, 64, 2, 2)
  assert_true(bg_r < 30 && bg_g < 30 && bg_b < 45)
}
