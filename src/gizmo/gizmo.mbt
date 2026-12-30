// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Active manipulation mode for a 3D transform gizmo.
#derive(Eq, @debug.Debug)
pub(all) enum GizmoMode {
  Translate
  Rotate
  Scale
}

///|
/// Selected axis or handle on a 3D transform gizmo.
#derive(Eq, @debug.Debug)
pub(all) enum GizmoAxis {
  None
  X
  Y
  Z
}

///|
/// Interactive 3D translate / rotate / scale coordinate gizmo.
#derive(Eq, @debug.Debug)
pub(all) struct TransformGizmo {
  mut origin : @moonmath.Vec3
  size : Float
  mode : GizmoMode
  mut active_axis : GizmoAxis
}

///|
/// Creates a transform gizmo anchored at `origin` with visual length `size`.
pub fn TransformGizmo::new(
  origin~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  size~ : Float = 1.0F,
  mode~ : GizmoMode = GizmoMode::Translate,
) -> TransformGizmo {
  {
    origin,
    size: if size > 0.01F {
      size
    } else {
      0.01F
    },
    mode,
    active_axis: GizmoAxis::None,
  }
}

///|
/// Closest distance between a ray and a finite line segment `[a, b]`.
fn ray_segment_distance(
  ray : @moonmath.Ray3,
  a : @moonmath.Vec3,
  b : @moonmath.Vec3,
) -> Float {
  let u = ray.direction
  let v = b - a
  let w0 = ray.origin - a
  let aa = u.dot(u)
  let bb = u.dot(v)
  let cc = v.dot(v)
  let dd = u.dot(w0)
  let ee = v.dot(w0)
  let denom = aa * cc - bb * bb
  let (sc, tc) = if denom < 1.0e-6F {
    let tc_raw = if bb > cc { dd / bb } else { ee / cc }
    let tc_c = if tc_raw < 0.0F {
      0.0F
    } else if tc_raw > 1.0F {
      1.0F
    } else {
      tc_raw
    }
    (0.0F, tc_c)
  } else {
    let s_raw = (bb * ee - cc * dd) / denom
    let t_raw = (aa * ee - bb * dd) / denom
    let s_c = if s_raw < 0.0F { 0.0F } else { s_raw }
    let t_c = if t_raw < 0.0F {
      0.0F
    } else if t_raw > 1.0F {
      1.0F
    } else {
      t_raw
    }
    (s_c, t_c)
  }
  let p_ray = ray.origin + u.scale(sc)
  let p_seg = a + v.scale(tc)
  (p_ray - p_seg).length()
}

///|
/// Unit vector corresponding to a gizmo axis.
pub fn gizmo_axis_vec(axis : GizmoAxis) -> @moonmath.Vec3 {
  match axis {
    X => @moonmath.Vec3::unit_x()
    Y => @moonmath.Vec3::unit_y()
    Z => @moonmath.Vec3::unit_z()
    None => @moonmath.Vec3::zero()
  }
}

///|
/// Tests a world-space ray against the X, Y, and Z axis handles and returns the closest hit.
pub fn TransformGizmo::pick_axis(
  self : TransformGizmo,
  ray : @moonmath.Ray3,
  threshold~ : Float = 0.12F,
) -> GizmoAxis {
  let dx = ray_segment_distance(
    ray,
    self.origin,
    self.origin + @moonmath.Vec3::unit_x().scale(self.size),
  )
  let dy = ray_segment_distance(
    ray,
    self.origin,
    self.origin + @moonmath.Vec3::unit_y().scale(self.size),
  )
  let dz = ray_segment_distance(
    ray,
    self.origin,
    self.origin + @moonmath.Vec3::unit_z().scale(self.size),
  )
  let mut best_d = threshold * self.size
  let mut best = GizmoAxis::None
  if dx < best_d {
    best_d = dx
    best = GizmoAxis::X
  }
  if dy < best_d {
    best_d = dy
    best = GizmoAxis::Y
  }
  if dz < best_d {
    best = GizmoAxis::Z
  }
  self.active_axis = best
  best
}

///|
/// Projects a point along a ray onto the closest point on the axis line through `origin`.
fn closest_param_on_axis(
  origin : @moonmath.Vec3,
  axis : @moonmath.Vec3,
  ray : @moonmath.Ray3,
) -> Float {
  let w0 = ray.origin - origin
  let b = axis.dot(ray.direction)
  let d = axis.dot(w0)
  let e = ray.direction.dot(w0)
  let denom = 1.0F - b * b
  if denom.abs() < 1.0e-6F {
    0.0F
  } else {
    (d - b * e) / denom
  }
}

///|
/// Computes the translation delta along `axis` between two drag rays.
pub fn TransformGizmo::drag_translate(
  self : TransformGizmo,
  axis : GizmoAxis,
  start_ray : @moonmath.Ray3,
  cur_ray : @moonmath.Ray3,
) -> @moonmath.Vec3 {
  let dir = gizmo_axis_vec(axis)
  if dir.length_squared() < 0.5F {
    return @moonmath.Vec3::zero()
  }
  let t0 = closest_param_on_axis(self.origin, dir, start_ray)
  let t1 = closest_param_on_axis(self.origin, dir, cur_ray)
  dir.scale(t1 - t0)
}

///|
/// Computes a rotation quaternion around `axis` from two unit vectors on the drag plane.
pub fn drag_rotate(
  axis : GizmoAxis,
  start_dir : @moonmath.Vec3,
  cur_dir : @moonmath.Vec3,
) -> @moonmath.Quat {
  let ax = gizmo_axis_vec(axis)
  if ax.length_squared() < 0.5F {
    return @moonmath.Quat::identity()
  }
  let s = (start_dir - ax.scale(start_dir.dot(ax))).normalize_or(
    @moonmath.Vec3::unit_x(),
  )
  let c = (cur_dir - ax.scale(cur_dir.dot(ax))).normalize_or(s)
  let sin_a = ax.dot(s.cross(c))
  let cos_a = s.dot(c)
  let angle = Float::from_double(
    @math.atan2(sin_a.to_double(), cos_a.to_double()),
  )
  @moonmath.Quat::from_axis_angle(ax, angle)
}

///|
/// Computes a per-axis scale multiplier from start/current drag distances.
pub fn drag_scale(
  axis : GizmoAxis,
  start_dist : Float,
  cur_dist : Float,
) -> @moonmath.Vec3 {
  let ratio = if start_dist.abs() > 1.0e-5F {
    let r = cur_dist / start_dist
    if r > 0.01F {
      r
    } else {
      0.01F
    }
  } else {
    1.0F
  }
  match axis {
    X => @moonmath.Vec3::new(ratio, 1.0F, 1.0F)
    Y => @moonmath.Vec3::new(1.0F, ratio, 1.0F)
    Z => @moonmath.Vec3::new(1.0F, 1.0F, ratio)
    None => @moonmath.Vec3::one()
  }
}
