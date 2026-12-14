// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "PointLight and SpotLight attenuation" {
  let pt = @light.PointLight::new(
    @moonmath.Vec3::new(0.0F, 2.0F, 0.0F),
    range=10.0F,
  )
  let near_a = pt.attenuation(@moonmath.Vec3::new(0.0F, 1.0F, 0.0F))
  let far_a = pt.attenuation(@moonmath.Vec3::new(0.0F, 12.0F, 0.0F))
  assert_true(near_a > 0.5F)
  assert_eq(far_a, 0.0F)

  let sp = @light.SpotLight::new(
    @moonmath.Vec3::new(0.0F, 5.0F, 0.0F),
    @moonmath.Vec3::new(0.0F, -1.0F, 0.0F),
    inner_cone=0.2F,
    outer_cone=0.5F,
  )
  assert_true(sp.attenuation(@moonmath.Vec3::zero()) > 0.1F)
  assert_eq(sp.attenuation(@moonmath.Vec3::new(10.0F, 5.0F, 0.0F)), 0.0F)
}

///|
test "compute_csm_splits produces monotonic cascades" {
  let splits = @light.compute_csm_splits(0.1F, 100.0F, count=4)
  assert_eq(splits.length(), 4)
  assert_true(splits[0].near_z < splits[0].far_z)
  assert_true(splits[0].far_z <= splits[1].far_z)
  assert_true(splits[1].far_z <= splits[2].far_z)
  assert_true(splits[2].far_z <= splits[3].far_z)
}
