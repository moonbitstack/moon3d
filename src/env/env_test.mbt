// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "atmosphere reddens toward sunset and produces no NaN" {
  let noon = @env.Atmosphere::new(
    sun_direction=@moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
  )
  let dusk = @env.Atmosphere::new(
    sun_direction=@moonmath.Vec3::new(0.0F, -0.05F, -1.0F),
  )
  let noon_t = noon.sun_transmittance(1.0F)
  let dusk_t = dusk.sun_transmittance(0.02F)
  // Blue scatters more strongly than red at low sun elevation.
  assert_true(dusk_t.x > dusk_t.z)
  assert_true(noon_t.z > dusk_t.z)
  let s_dusk = dusk.eval_sky(@moonmath.Vec3::new(0.0F, 0.2F, -1.0F))
  assert_true(s_dusk.x >= 0.0F && s_dusk.y >= 0.0F && s_dusk.z >= 0.0F)
}

///|
test "height fog is identity at zero distance and attenuates with distance" {
  let fog = @env.HeightFog::new(density=0.05F, height_falloff=0.1F)
  let t0 = fog.transmittance(0.0F, 0.0F)
  let t1 = fog.transmittance(20.0F, 0.0F)
  let t2 = fog.transmittance(100.0F, 0.0F)
  assert_true((t0 - 1.0F).abs() < 1.0e-5F)
  assert_true(t1 < t0 && t2 < t1)
  let col = @moonmath.Vec3::new(1.0F, 0.0F, 0.0F)
  let applied = fog.apply(col, 0.0F, 0.0F)
  assert_true((applied.x - 1.0F).abs() < 1.0e-5F)
}

///|
test "froxel grid slice depths increase exponentially" {
  let grid = @env.FroxelGrid::new(
    width=80,
    height=45,
    depth=32,
    near=0.5F,
    far=100.0F,
  )
  let d0 = grid.slice_depth(0)
  let d16 = grid.slice_depth(16)
  let d32 = grid.slice_depth(32)
  assert_true((d0 - 0.5F).abs() < 1.0e-4F)
  assert_true((d32 - 100.0F).abs() < 1.0e-3F)
  assert_true(d0 < d16 && d16 < d32)
  assert_eq(grid.cell_index(79, 44, 31), 80 * 45 * 32 - 1)

  assert_true(@env.sky_transmittance_wgsl.contains("fn cs_transmittance"))
  assert_true(@env.sky_atmos_wgsl.contains("fn fs_sky"))
  assert_true(@env.froxel_fog_wgsl.contains("fn cs_froxel"))
}
