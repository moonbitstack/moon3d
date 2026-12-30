// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "BlendShape morph targets and DQS cylinder twist preserve radius" {
  let base = [@moonmath.Vec3::new(0.0F, 0.0F, 0.0F)]
  let t = @skin.MorphTarget::new("lift", [@moonmath.Vec3::new(0.0F, 2.0F, 0.0F)])
  let morphed = @skin.apply_morph_positions(base, [t], [0.5F])
  assert_true((morphed[0].y - 1.0F).abs() < 1.0e-5F)

  // DQS 180-degree twist midpoint preserves >98% radius.
  let p = @moonmath.Vec3::new(1.0F, 0.0F, 0.0F)
  let dq0 = @skin.DualQuat::identity()
  let q_half = @moonmath.Quat::from_axis_angle(
    @moonmath.Vec3::unit_y(),
    3.1415927F * 0.99F,
  )
  let dq1 = @skin.DualQuat::from_rt(q_half, @moonmath.Vec3::zero())
  let res = @skin.dqs_skin_point(p, [dq0, dq1], [0, 1], [0.5F, 0.5F])
  let radius = (res.x * res.x + res.z * res.z).sqrt()
  assert_true(radius > 0.98F)

  let nrm = @skin.dqs_skin_normal(
    @moonmath.Vec3::unit_x(),
    [dq0, dq1],
    [0, 1],
    [0.5F, 0.5F],
  )
  assert_true((nrm.length() - 1.0F).abs() < 1.0e-4F)
}
