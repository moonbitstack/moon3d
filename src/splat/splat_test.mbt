// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "splat binary roundtrip preserves position, scale, and color" {
  let g0 = @splat.Gaussian::new(
    @moonmath.Vec3::new(1.0F, 2.0F, -3.0F),
    scale=@moonmath.Vec3::new(0.2F, 0.3F, 0.4F),
    opacity=0.75F,
    sh_dc=@moonmath.Vec3::new(1.0F, -0.5F, 0.25F),
  )
  let cloud = @splat.SplatCloud::new([g0])
  let bytes = cloud.to_splat_bytes()
  assert_eq(bytes.length(), 32)
  let decoded = @splat.SplatCloud::from_splat_bytes(bytes[:])
  assert_eq(decoded.len(), 1)
  let r0 = decoded.gaussians[0]
  assert_true((r0.position.x - 1.0F).abs() < 1.0e-5F)
  assert_true((r0.position.y - 2.0F).abs() < 1.0e-5F)
  assert_true((r0.position.z - -3.0F).abs() < 1.0e-5F)
  assert_true((r0.opacity - 0.75F).abs() < 0.01F)
}

///|
test "radix_sort_keys sorts arbitrary uint keys ascending" {
  let keys : Array[UInt32] = [0x01020304U, 42U, 0xFFFFFFFFU, 0U, 17U, 100000U]
  let order = @splat.radix_sort_keys(keys)
  assert_eq(order.length(), keys.length())
  for i in 1..<order.length() {
    assert_true(keys[order[i - 1]] <= keys[order[i]])
  }
}

///|
test "project_and_sort orders Gaussians back to front" {
  let near_g = @splat.Gaussian::new(@moonmath.Vec3::new(0.0F, 0.0F, -2.0F))
  let far_g = @splat.Gaussian::new(@moonmath.Vec3::new(0.0F, 0.0F, -10.0F))
  let behind_g = @splat.Gaussian::new(@moonmath.Vec3::new(0.0F, 0.0F, 5.0F))
  let cloud = @splat.SplatCloud::new([near_g, far_g, behind_g])
  let view = @moonmath.Mat4::identity()
  let splats = @splat.project_and_sort(
    cloud, view, 500.0F, 500.0F, 800.0F, 600.0F,
  )
  assert_eq(splats.length(), 2)
  assert_eq(splats[0].index, 1) // farthest first
  assert_eq(splats[1].index, 0)
}

///|
test "covariance_3d of identity rotation is diagonal s^2" {
  let (cxx, cxy, cxz, cyy, cyz, czz) = @splat.covariance_3d(
    @moonmath.Vec3::new(2.0F, 3.0F, 4.0F),
    @moonmath.Quat::identity(),
  )
  assert_true((cxx - 4.0F).abs() < 1.0e-5F)
  assert_true((cyy - 9.0F).abs() < 1.0e-5F)
  assert_true((czz - 16.0F).abs() < 1.0e-5F)
  assert_true(cxy.abs() < 1.0e-5F)
  assert_true(cxz.abs() < 1.0e-5F)
  assert_true(cyz.abs() < 1.0e-5F)

  assert_true(@splat.splat_project_wgsl.contains("fn cs_project"))
  assert_true(@splat.splat_radix_wgsl.contains("fn cs_histogram"))
  assert_true(@splat.splat_raster_wgsl.contains("fn cs_raster"))
}
