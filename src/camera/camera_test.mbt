// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Camera view_projection and screen_ray" {
  let cam = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
    target=@moonmath.Vec3::zero(),
    aspect=1.0F,
  )
  let ray = cam.screen_ray(0.0F, 0.0F)
  assert_true(ray.direction.z < -0.9F)
  let frustum = cam.frustum().unwrap()
  assert_true(frustum.contains_point(@moonmath.Vec3::zero()))
}

///|
test "Camera orthographic projection" {
  let cam = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 10.0F),
    target=@moonmath.Vec3::zero(),
    aspect=2.0F,
    projection=@camera.Projection::Orthographic(
      half_height=3.0F,
      near=0.1F,
      far=50.0F,
    ),
  )
  let vp = cam.view_projection()
  let p = vp.transform_point(@moonmath.Vec3::new(0.0F, 0.0F, 0.0F))
  assert_true(p.x.abs() < 0.01F && p.y.abs() < 0.01F)
}

///|
test "OrbitController orbit, zoom, pan" {
  let ctrl = @camera.OrbitController::new(distance=4.0F, yaw=0.0F, pitch=0.0F)
  ctrl.zoom(-1.5F)
  assert_true((ctrl.distance - 2.5F).abs() < 1.0e-5F)
  ctrl.orbit(1.5707964F, 0.2F)
  let cam = ctrl.to_camera()
  assert_true(cam.position.x > 2.0F)
  ctrl.pan(1.0F, 0.0F)
  assert_true(ctrl.target.length() > 0.5F)
}

///|
test "FirstPersonController look and move_local" {
  let fps = @camera.FirstPersonController::new(
    position=@moonmath.Vec3::zero(),
    yaw=0.0F,
    pitch=0.0F,
  )
  fps.move_local(2.0F, 0.0F, 1.0F)
  assert_true((fps.position.z + 2.0F).abs() < 1.0e-4F)
  assert_true((fps.position.y - 1.0F).abs() < 1.0e-4F)
  fps.look(0.5F, 0.2F)
  let cam = fps.to_camera()
  assert_true(cam.forward().x > 0.0F)
}
