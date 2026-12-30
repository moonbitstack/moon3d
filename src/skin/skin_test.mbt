// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "DQS preserves cylinder radius under 180-degree twist vs LBS collapse" {
  let half_pi = 1.5707964F
  let q_twist = @moonmath.Quat::from_axis_angle(
    @moonmath.Vec3::unit_y(),
    3.1415927F,
  )
  let p = @moonmath.Vec3::new(1.0F, 0.0F, 0.0F)
  let joints : FixedArray[Int32] = [0, 1]
  let weights : FixedArray[Float] = [0.5F, 0.5F]

  let dq_palette = [
    @skin.DualQuat::identity(),
    @skin.DualQuat::from_rt(q_twist, @moonmath.Vec3::zero()),
  ]
  let dqs_p = @skin.dqs_skin_point(p, dq_palette, joints, weights)
  let dqs_r = dqs_p.length()
  assert_true(dqs_r > 0.98F && dqs_r < 1.02F)

  let m_palette = [
    @moonmath.Mat4::identity(),
    @moonmath.Mat4::from_quat(q_twist),
  ]
  let lbs_p = @skin.lbs_skin_point(p, m_palette, joints, weights)
  // LBS collapses opposite 180-degree bones to near zero radius.
  assert_true(lbs_p.length() < 0.05F)

  // Translation sanity check with a 90-degree rotation.
  let q90 = @moonmath.Quat::from_axis_angle(@moonmath.Vec3::unit_y(), half_pi)
  let dq = @skin.DualQuat::from_rt(q90, @moonmath.Vec3::new(0.0F, 2.0F, 0.0F))
  let tp = dq.transform_point(@moonmath.Vec3::new(1.0F, 0.0F, 0.0F))
  assert_true((tp.y - 2.0F).abs() < 1.0e-4F)
  assert_true((tp.z + 1.0F).abs() < 1.0e-4F)

  let packed = @skin.pack_dqs_palette(dq_palette)
  assert_eq(packed.length(), dq_palette.length() * 8)
  assert_true(@skin.lbs_skin_wgsl.contains("fn cs_lbs"))
  assert_true(@skin.dqs_skin_wgsl.contains("fn cs_dqs"))
  assert_true(@skin.morph_wgsl.contains("fn cs_morph"))
}
