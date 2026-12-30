// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Exponentially damped quaternion trackball (Arcball) camera controller.
#derive(Eq, @debug.Debug)
pub(all) struct TrackballController {
  mut target : @moonmath.Vec3
  mut distance : Float
  mut orientation : @moonmath.Quat
  mut angular_vel : @moonmath.Vec3
  damping : Float
  min_distance : Float
  max_distance : Float
}

///|
/// Creates a trackball controller orbiting `target` at `distance`.
pub fn TrackballController::new(
  target~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  distance~ : Float = 5.0F,
  damping~ : Float = 8.0F,
  min_distance~ : Float = 0.5F,
  max_distance~ : Float = 500.0F,
) -> TrackballController {
  let lo = if min_distance > 0.01F { min_distance } else { 0.01F }
  let hi = if max_distance > lo { max_distance } else { lo + 1.0F }
  {
    target,
    distance: clamp_f(distance, lo, hi),
    orientation: @moonmath.Quat::identity(),
    angular_vel: @moonmath.Vec3::zero(),
    damping: if damping > 0.0F {
      damping
    } else {
      0.0F
    },
    min_distance: lo,
    max_distance: hi,
  }
}

///|
/// Rotates the trackball orientation by incremental yaw and pitch angles (radians).
pub fn TrackballController::rotate(
  self : TrackballController,
  d_yaw : Float,
  d_pitch : Float,
) -> Unit {
  let qy = @moonmath.Quat::from_axis_angle(@moonmath.Vec3::unit_y(), d_yaw)
  let qx = @moonmath.Quat::from_axis_angle(@moonmath.Vec3::unit_x(), d_pitch)
  self.orientation = (qy * self.orientation * qx).normalize()
}

///|
/// Injects angular velocity impulse (radians/sec) for inertial trackball spin.
pub fn TrackballController::impulse(
  self : TrackballController,
  omega : @moonmath.Vec3,
) -> Unit {
  self.angular_vel = self.angular_vel + omega
}

///|
/// Advances inertial damping by `dt` seconds.
pub fn TrackballController::update(
  self : TrackballController,
  dt : Float,
) -> Unit {
  if dt <= 0.0F {
    return
  }
  let speed = self.angular_vel.length()
  if speed > 1.0e-5F {
    let axis = self.angular_vel.divide(speed)
    let dq = @moonmath.Quat::from_axis_angle(axis, speed * dt)
    self.orientation = (dq * self.orientation).normalize()
    let decay = Float::from_double(@math.exp(-(self.damping * dt).to_double()))
    self.angular_vel = self.angular_vel.scale(decay)
  }
}

///|
/// Adjusts trackball distance clamped to `[min_distance, max_distance]`.
pub fn TrackballController::zoom(
  self : TrackballController,
  delta : Float,
) -> Unit {
  self.distance = clamp_f(
    self.distance + delta,
    self.min_distance,
    self.max_distance,
  )
}

///|
fn quat_rot(q : @moonmath.Quat, v : @moonmath.Vec3) -> @moonmath.Vec3 {
  let r = @moonmath.Vec3::new(q.x, q.y, q.z)
  v + r.cross(r.cross(v) + v.scale(q.w)).scale(2.0F)
}

///|
/// Builds a `Camera` from the current trackball state.
pub fn TrackballController::to_camera(
  self : TrackballController,
  aspect~ : Float = 16.0F / 9.0F,
  projection~ : Projection = Projection::PerspectiveReversedZ(
    fov_y=0.7853982F,
    near=0.05F,
  ),
) -> Camera {
  let offset = quat_rot(
    self.orientation,
    @moonmath.Vec3::new(0.0F, 0.0F, self.distance),
  )
  let up = quat_rot(self.orientation, @moonmath.Vec3::unit_y())
  Camera::new(
    position=self.target + offset,
    target=self.target,
    up~,
    aspect~,
    projection~,
  )
}

///|
/// Applies an oblique near clip plane (Lengyel's method) to a projection matrix.
/// `clip_plane` is `(nx, ny, nz, d)` in camera space.
pub fn oblique_clip_projection(
  proj : @moonmath.Mat4,
  clip_plane : @moonmath.Vec4,
) -> @moonmath.Mat4 {
  let m = proj.to_array()
  let sgn = fn(x : Float) -> Float {
    if x > 0.0F {
      1.0F
    } else if x < 0.0F {
      -1.0F
    } else {
      0.0F
    }
  }
  let qx = (sgn(clip_plane.x) + m[8]) / m[0]
  let qy = (sgn(clip_plane.y) + m[9]) / m[5]
  let qz = -1.0F
  let qw = (1.0F + m[10]) / m[14]
  let dot = clip_plane.x * qx +
    clip_plane.y * qy +
    clip_plane.z * qz +
    clip_plane.w * qw
  if dot.abs() < 1.0e-6F {
    return proj
  }
  let scale = 1.0F / dot
  let c = @moonmath.Vec4::new(
    clip_plane.x * scale,
    clip_plane.y * scale,
    clip_plane.z * scale,
    clip_plane.w * scale,
  )
  m[2] = c.x
  m[6] = c.y
  m[10] = c.z
  m[14] = c.w
  @moonmath.Mat4::from_array(m)
}

///|
/// Computes infinite-far Reversed-Z NDC depth `near / view_z` in `(0, 1]`.
pub fn reversed_z_depth(view_z : Float, near : Float) -> Float {
  let n = if near > 1.0e-4F { near } else { 1.0e-4F }
  let z = if view_z > n { view_z } else { n }
  n / z
}
