// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Unit dual quaternion representing a rigid bone transform (rotation + translation).
#derive(Eq, @debug.Debug)
pub(all) struct DualQuat {
  real : @moonmath.Quat
  dual : @moonmath.Quat
}

///|
fn q_scale(q : @moonmath.Quat, s : Float) -> @moonmath.Quat {
  @moonmath.Quat::new(q.x * s, q.y * s, q.z * s, q.w * s)
}

///|
/// Constructs a rigid dual quaternion from a unit rotation and translation vector.
pub fn DualQuat::from_rt(
  rotation : @moonmath.Quat,
  translation : @moonmath.Vec3,
) -> DualQuat {
  let r = if rotation.length_squared() > 1.0e-12F {
    rotation.normalize()
  } else {
    @moonmath.Quat::identity()
  }
  let t = @moonmath.Quat::new(translation.x, translation.y, translation.z, 0.0F)
  let d = q_scale(t * r, 0.5F)
  { real: r, dual: d, }
}

///|
/// Identity rigid dual quaternion.
pub fn DualQuat::identity() -> DualQuat {
  {
    real: @moonmath.Quat::identity(),
    dual: @moonmath.Quat::new(0.0F, 0.0F, 0.0F, 0.0F),
  }
}

///|
/// Transforms a 3D point using this unit dual quaternion.
pub fn DualQuat::transform_point(
  self : DualQuat,
  p : @moonmath.Vec3,
) -> @moonmath.Vec3 {
  let len_sq = self.real.length_squared()
  if len_sq <= 1.0e-12F {
    return p
  }
  let inv_len = 1.0F / len_sq.sqrt()
  let r = q_scale(self.real, inv_len)
  let d = q_scale(self.dual, inv_len)
  let rv = @moonmath.Vec3::new(r.x, r.y, r.z)
  let dv = @moonmath.Vec3::new(d.x, d.y, d.z)
  let t = (dv.scale(r.w) - rv.scale(d.w) + rv.cross(dv)).scale(2.0F)
  let rot_p = p + rv.cross(rv.cross(p) + p.scale(r.w)).scale(2.0F)
  rot_p + t
}

///|
/// Linear Blend Skinning (LBS) over a palette of bone matrices and up to 4 influences.
pub fn lbs_skin_point(
  p : @moonmath.Vec3,
  palette : Array[@moonmath.Mat4],
  joints : FixedArray[Int32],
  weights : FixedArray[Float],
) -> @moonmath.Vec3 {
  let mut acc = @moonmath.Vec3::zero()
  let mut total_w = 0.0F
  let n = if joints.length() < weights.length() {
    joints.length()
  } else {
    weights.length()
  }
  for i in 0..<n {
    let w = weights[i]
    let ji = joints[i]
    if w > 0.0F && ji >= 0 && ji < palette.length() {
      acc = acc + palette[ji].transform_point(p).scale(w)
      total_w = total_w + w
    }
  }
  if total_w > 1.0e-6F {
    acc.scale(1.0F / total_w)
  } else {
    p
  }
}

///|
/// Dual Quaternion Skinning (DQS) preserving volume under large joint twists.
pub fn dqs_skin_point(
  p : @moonmath.Vec3,
  palette : Array[DualQuat],
  joints : FixedArray[Int32],
  weights : FixedArray[Float],
) -> @moonmath.Vec3 {
  let n = if joints.length() < weights.length() {
    joints.length()
  } else {
    weights.length()
  }
  let mut rx = 0.0F
  let mut ry = 0.0F
  let mut rz = 0.0F
  let mut rw = 0.0F
  let mut dx = 0.0F
  let mut dy = 0.0F
  let mut dz = 0.0F
  let mut dw = 0.0F
  let mut ref_set = false
  let mut ref_q = @moonmath.Quat::identity()
  for i in 0..<n {
    let w = weights[i]
    let ji = joints[i]
    if w > 0.0F && ji >= 0 && ji < palette.length() {
      let dq = palette[ji]
      let sign = if !ref_set {
        ref_set = true
        ref_q = dq.real
        1.0F
      } else if ref_q.x * dq.real.x +
        ref_q.y * dq.real.y +
        ref_q.z * dq.real.z +
        ref_q.w * dq.real.w <
        0.0F {
        -1.0F
      } else {
        1.0F
      }
      let ws = w * sign
      rx = rx + dq.real.x * ws
      ry = ry + dq.real.y * ws
      rz = rz + dq.real.z * ws
      rw = rw + dq.real.w * ws
      dx = dx + dq.dual.x * ws
      dy = dy + dq.dual.y * ws
      dz = dz + dq.dual.z * ws
      dw = dw + dq.dual.w * ws
    }
  }
  if !ref_set {
    return p
  }
  let blended : DualQuat = {
    real: @moonmath.Quat::new(rx, ry, rz, rw),
    dual: @moonmath.Quat::new(dx, dy, dz, dw),
  }
  blended.transform_point(p)
}
