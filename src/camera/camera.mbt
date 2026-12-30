// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Camera projection mode.
#derive(Eq, @debug.Debug)
pub(all) enum Projection {
  Perspective(fov_y~ : Float, near~ : Float, far~ : Float)
  PerspectiveReversedZ(fov_y~ : Float, near~ : Float)
  Orthographic(half_height~ : Float, near~ : Float, far~ : Float)
}

///|
/// 3D camera with view and projection transforms.
#derive(Eq, @debug.Debug)
pub(all) struct Camera {
  position : @moonmath.Vec3
  target : @moonmath.Vec3
  up : @moonmath.Vec3
  aspect : Float
  projection : Projection
}

///|
/// Creates a camera looking from `position` at `target`; the default projection is perspective.
pub fn Camera::new(
  position~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
  target~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  up~ : @moonmath.Vec3 = @moonmath.Vec3::unit_y(),
  aspect~ : Float = 16.0F / 9.0F,
  projection~ : Projection = Projection::Perspective(
    fov_y=0.7853982F,
    near=0.1F,
    far=100.0F,
  ),
) -> Camera {
  let safe_aspect = if aspect > 0.0001F { aspect } else { 1.0F }
  { position, target, up, aspect: safe_aspect, projection, }
}

///|
/// Unit direction the camera looks along, from position towards target.
pub fn Camera::forward(self : Camera) -> @moonmath.Vec3 {
  let diff = self.target - self.position
  if diff.length_squared() <= 1.0e-12F {
    @moonmath.Vec3::new(0.0F, 0.0F, -1.0F)
  } else {
    diff.normalize()
  }
}

///|
/// Unit vector pointing to the camera's right.
pub fn Camera::right(self : Camera) -> @moonmath.Vec3 {
  let f = self.forward()
  let up_n = if self.up.length_squared() <= 1.0e-12F {
    @moonmath.Vec3::unit_y()
  } else {
    self.up.normalize()
  }
  let r = f.cross(up_n)
  if r.length_squared() <= 1.0e-12F {
    @moonmath.Vec3::unit_x()
  } else {
    r.normalize()
  }
}

///|
/// Unit up vector orthogonal to the view direction.
pub fn Camera::up_vector(self : Camera) -> @moonmath.Vec3 {
  self.right().cross(self.forward()).normalize()
}

///|
/// View matrix transforming world space into camera space.
pub fn Camera::view_matrix(self : Camera) -> @moonmath.Mat4 {
  @moonmath.Mat4::look_at(self.position, self.target, self.up)
}

///|
/// Projection matrix mapping camera space to the 0..1 depth range.
/// `PerspectiveReversedZ` maps near to 1 and infinity to 0.
pub fn Camera::projection_matrix(self : Camera) -> @moonmath.Mat4 {
  match self.projection {
    Perspective(fov_y~, near~, far~) =>
      @moonmath.Mat4::perspective(fov_y, self.aspect, near, far)
    PerspectiveReversedZ(fov_y~, near~) => {
      let safe_near = if near > 0.0001F { near } else { 0.0001F }
      let f = 1.0F / Float::from_double(@math.tan(fov_y.to_double() * 0.5))
      @moonmath.Mat4::from_array([
        f / self.aspect,
        0.0F,
        0.0F,
        0.0F,
        0.0F,
        f,
        0.0F,
        0.0F,
        0.0F,
        0.0F,
        0.0F,
        -1.0F,
        0.0F,
        0.0F,
        safe_near,
        0.0F,
      ])
    }
    Orthographic(half_height~, near~, far~) => {
      let half_w = half_height * self.aspect
      @moonmath.Mat4::orthographic(
        -half_w,
        half_w,
        -half_height,
        half_height,
        near,
        far,
      )
    }
  }
}

///|
/// Returns true when the camera uses an infinite-far reversed-Z projection.
pub fn Camera::is_reversed_z(self : Camera) -> Bool {
  match self.projection {
    PerspectiveReversedZ(..) => true
    _ => false
  }
}

///|
/// Combined projection times view matrix.
pub fn Camera::view_projection(self : Camera) -> @moonmath.Mat4 {
  self.projection_matrix() * self.view_matrix()
}

///|
/// Six-plane frustum of the camera, or None when the matrix is degenerate.
pub fn Camera::frustum(self : Camera) -> @moonmath.Frustum? {
  @moonmath.Frustum::from_matrix(self.view_projection())
}

///|
/// Cast a ray in world space from normalised device coordinates in [-1, 1]^2.
pub fn Camera::screen_ray(
  self : Camera,
  ndc_x : Float,
  ndc_y : Float,
) -> @moonmath.Ray3 {
  let inv = self.view_projection().inverse()
  match inv {
    Some(m) => {
      let near_p = m.transform_point(@moonmath.Vec3::new(ndc_x, ndc_y, 0.0F))
      let far_p = m.transform_point(@moonmath.Vec3::new(ndc_x, ndc_y, 1.0F))
      let dir = (far_p - near_p).normalize_or(self.forward())
      @moonmath.Ray3::new(near_p, dir)
    }
    None => @moonmath.Ray3::new(self.position, self.forward())
  }
}

///|
fn clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Spherical orbit controller around a target point.
#derive(Eq, @debug.Debug)
pub(all) struct OrbitController {
  mut target : @moonmath.Vec3
  mut distance : Float
  mut yaw : Float
  mut pitch : Float
  min_distance : Float
  max_distance : Float
}

///|
/// Creates an orbit controller around `target`; distance is clamped to the given bounds.
pub fn OrbitController::new(
  target~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  distance~ : Float = 5.0F,
  yaw~ : Float = 0.0F,
  pitch~ : Float = 0.35F,
  min_distance~ : Float = 0.5F,
  max_distance~ : Float = 500.0F,
) -> OrbitController {
  let lo = if min_distance > 0.01F { min_distance } else { 0.01F }
  let hi = if max_distance > lo { max_distance } else { lo + 1.0F }
  {
    target,
    distance: clamp_f(distance, lo, hi),
    yaw,
    pitch: clamp_f(pitch, -1.5F, 1.5F),
    min_distance: lo,
    max_distance: hi,
  }
}

///|
/// Adds yaw and pitch deltas; pitch is clamped to ±1.5 radians.
pub fn OrbitController::orbit(
  self : OrbitController,
  d_yaw : Float,
  d_pitch : Float,
) -> Unit {
  self.yaw = self.yaw + d_yaw
  self.pitch = clamp_f(self.pitch + d_pitch, -1.5F, 1.5F)
}

///|
/// Moves the eye by `delta` metres, clamped to the distance bounds.
pub fn OrbitController::zoom(self : OrbitController, delta : Float) -> Unit {
  self.distance = clamp_f(
    self.distance + delta,
    self.min_distance,
    self.max_distance,
  )
}

///|
/// Slides the orbit target across the camera's right/up plane.
pub fn OrbitController::pan(
  self : OrbitController,
  dx : Float,
  dy : Float,
) -> Unit {
  let cam = self.to_camera()
  self.target = self.target + cam.right().scale(dx) + cam.up_vector().scale(dy)
}

///|
/// Builds the camera for the current target, distance, yaw and pitch.
pub fn OrbitController::to_camera(
  self : OrbitController,
  aspect~ : Float = 16.0F / 9.0F,
  projection~ : Projection = Projection::Perspective(
    fov_y=0.7853982F,
    near=0.1F,
    far=100.0F,
  ),
) -> Camera {
  let cp = Float::from_double(@math.cos(self.pitch.to_double()))
  let sp = Float::from_double(@math.sin(self.pitch.to_double()))
  let cy = Float::from_double(@math.cos(self.yaw.to_double()))
  let sy = Float::from_double(@math.sin(self.yaw.to_double()))
  let offset = @moonmath.Vec3::new(
    self.distance * cp * sy,
    self.distance * sp,
    self.distance * cp * cy,
  )
  Camera::new(
    position=self.target + offset,
    target=self.target,
    up=@moonmath.Vec3::unit_y(),
    aspect~,
    projection~,
  )
}

///|
/// First-person free-fly camera controller.
#derive(Eq, @debug.Debug)
pub(all) struct FirstPersonController {
  mut position : @moonmath.Vec3
  mut yaw : Float
  mut pitch : Float
  up : @moonmath.Vec3
}

///|
/// Creates a free-fly controller at `position`; yaw 0 faces -Z.
pub fn FirstPersonController::new(
  position~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.0F, 1.6F, 5.0F),
  yaw~ : Float = 0.0F,
  pitch~ : Float = 0.0F,
  up~ : @moonmath.Vec3 = @moonmath.Vec3::unit_y(),
) -> FirstPersonController {
  { position, yaw, pitch: clamp_f(pitch, -1.5F, 1.5F), up, }
}

///|
/// Adds yaw and pitch deltas; pitch is clamped to ±1.5 radians.
pub fn FirstPersonController::look(
  self : FirstPersonController,
  d_yaw : Float,
  d_pitch : Float,
) -> Unit {
  self.yaw = self.yaw + d_yaw
  self.pitch = clamp_f(self.pitch + d_pitch, -1.5F, 1.5F)
}

///|
/// Unit direction the controller faces from its yaw and pitch.
pub fn FirstPersonController::forward(
  self : FirstPersonController,
) -> @moonmath.Vec3 {
  let cp = Float::from_double(@math.cos(self.pitch.to_double()))
  let sp = Float::from_double(@math.sin(self.pitch.to_double()))
  let cy = Float::from_double(@math.cos(self.yaw.to_double()))
  let sy = Float::from_double(@math.sin(self.yaw.to_double()))
  @moonmath.Vec3::new(cp * sy, sp, -cp * cy).normalize()
}

///|
/// Moves the controller along its own forward, right and up axes.
pub fn FirstPersonController::move_local(
  self : FirstPersonController,
  forward_amt : Float,
  right_amt : Float,
  up_amt : Float,
) -> Unit {
  let fwd = self.forward()
  let right = fwd.cross(self.up).normalize_or(@moonmath.Vec3::unit_x())
  self.position = self.position +
    fwd.scale(forward_amt) +
    right.scale(right_amt) +
    self.up.scale(up_amt)
}

///|
/// Builds a camera at the controller position looking along its forward vector.
pub fn FirstPersonController::to_camera(
  self : FirstPersonController,
  aspect~ : Float = 16.0F / 9.0F,
  projection~ : Projection = Projection::Perspective(
    fov_y=0.7853982F,
    near=0.1F,
    far=100.0F,
  ),
) -> Camera {
  let fwd = self.forward()
  Camera::new(
    position=self.position,
    target=self.position + fwd,
    up=self.up,
    aspect~,
    projection~,
  )
}
