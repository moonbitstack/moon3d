// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "ExtendedPbr clearcoat and unlit modes work" {
  let n = @moonmath.Vec3::unit_y()
  let v = @moonmath.Vec3::unit_y()
  let l = @moonmath.Vec3::unit_y()
  let white = @moonrgba.Color::rgb(255, 255, 255)
  let unlit = @material.ExtendedPbr::new(
    base=@material.PbrMaterial::new(albedo=@moonrgba.Color::rgb(120, 60, 200)),
    unlit=true,
  )
  let c = @material.evaluate_extended_pbr(unlit, n, v, l, white)
  assert_eq(c.rgb8(), (120, 60, 200))

  assert_true((@material.ior_to_f0(1.5F) - 0.04F).abs() < 1.0e-4F)
  let cc = @material.ExtendedPbr::new(
    clearcoat=1.0F,
    sheen_color=@moonrgba.Color::rgb(255, 200, 180),
  )
  let cc_u = (cc as &@material.Material).pack_uniforms()
  assert_eq(cc_u.length(), 16)
}

///|
test "RampLut, MatCap UV, Kajiya-Kay and smooth outline normals" {
  let lut = @material.RampLut::new([
    @moonmath.Vec3::new(0.0F, 0.0F, 0.0F),
    @moonmath.Vec3::new(1.0F, 1.0F, 1.0F),
  ])
  let mid = lut.sample(0.5F)
  assert_true((mid.x - 0.5F).abs() < 1.0e-5F)

  let uv = @material.matcap_uv(@moonmath.Vec3::unit_z())
  assert_true((uv.x - 0.5F).abs() < 1.0e-5F)
  assert_true((uv.y - 0.5F).abs() < 1.0e-5F)

  let spec = @material.kajiya_kay_specular(
    @moonmath.Vec3::unit_y(),
    @moonmath.Vec3::unit_x(),
    16.0F,
  )
  assert_true((spec - 1.0F).abs() < 1.0e-4F)

  let face = @material.sdf_face_shadow(
    @moonmath.Vec3::unit_z(),
    @moonmath.Vec3::unit_x(),
    @moonmath.Vec3::unit_z(),
    0.5F,
  )
  assert_true(face > 0.9F)

  let sn = @material.smooth_outline_normals(
    [@moonmath.Vec3::zero(), @moonmath.Vec3::zero()],
    [@moonmath.Vec3::unit_x(), @moonmath.Vec3::unit_y()],
  )
  assert_true((sn[0].x - sn[0].y).abs() < 1.0e-4F)

  let packed = lut.pack_rgba8(width=16)
  assert_eq(packed.length(), 16 * 4)
  assert_eq(packed[0], b'\x00')
  assert_eq(packed[15 * 4], b'\xFF')

  let ibl = @material.IblEnv::uniform(@moonmath.Vec3::splat(1.0F))
  assert_eq(ibl.pack_sh_uniforms().length(), 36)
  assert_true(@material.pbr_filament_wgsl.contains("v_smith_ggx"))
  assert_true(@material.pbr_filament_wgsl.contains("eval_sh_irradiance"))
  assert_true(@material.toon_npr_wgsl.contains("sdf_tex"))
  assert_true(@material.toon_outline_wgsl.contains("smooth_normal"))
}
