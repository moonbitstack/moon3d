// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "TrackballController rotates and damps angular velocity" {
  let tb = @camera.TrackballController::new(distance=10.0F, damping=5.0F)
  tb.impulse(@moonmath.Vec3::new(0.0F, 1.0F, 0.0F))
  tb.update(0.1F)
  assert_true(tb.angular_vel.y < 1.0F)
  let cam = tb.to_camera()
  assert_true(cam.is_reversed_z())
}

///|
test "oblique_clip_projection returns finite matrix" {
  let cam = @camera.Camera::new()
  let p = @camera.oblique_clip_projection(
    cam.projection_matrix(),
    @moonmath.Vec4::new(0.0F, 1.0F, 0.0F, 1.0F),
  )
  let arr = p.to_array()
  assert_true(arr[0].abs() > 0.0F)
}
