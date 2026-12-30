// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Sparse/dense vertex morph target (BlendShape) delta arrays.
#derive(Eq, @debug.Debug)
pub(all) struct MorphTarget {
  name : String
  position_deltas : Array[@moonmath.Vec3]
  normal_deltas : Array[@moonmath.Vec3]
}

///|
/// Creates a named morph target from per-vertex position deltas and optional normal deltas.
pub fn MorphTarget::new(
  name : String,
  position_deltas : Array[@moonmath.Vec3],
  normal_deltas~ : Array[@moonmath.Vec3] = [],
) -> MorphTarget {
  { name, position_deltas, normal_deltas, }
}

///|
/// Evaluates weighted BlendShape morph deformation onto a base vertex position array.
pub fn apply_morph_positions(
  base : Array[@moonmath.Vec3],
  targets : Array[MorphTarget],
  weights : Array[Float],
) -> Array[@moonmath.Vec3] {
  let n = base.length()
  let out : Array[@moonmath.Vec3] = Array::makei(n, fn(i) { base[i] })
  let tcount = if targets.length() < weights.length() {
    targets.length()
  } else {
    weights.length()
  }
  for ti in 0..<tcount {
    let w = weights[ti]
    if w.abs() > 1.0e-6F {
      let deltas = targets[ti].position_deltas
      let lim = if deltas.length() < n { deltas.length() } else { n }
      for vi in 0..<lim {
        out[vi] = out[vi] + deltas[vi].scale(w)
      }
    }
  }
  out
}

///|
/// Evaluates weighted BlendShape morph deformation onto unit vertex normals.
pub fn apply_morph_normals(
  base : Array[@moonmath.Vec3],
  targets : Array[MorphTarget],
  weights : Array[Float],
) -> Array[@moonmath.Vec3] {
  let n = base.length()
  let out : Array[@moonmath.Vec3] = Array::makei(n, fn(i) { base[i] })
  let tcount = if targets.length() < weights.length() {
    targets.length()
  } else {
    weights.length()
  }
  for ti in 0..<tcount {
    let w = weights[ti]
    if w.abs() > 1.0e-6F {
      let deltas = targets[ti].normal_deltas
      let lim = if deltas.length() < n { deltas.length() } else { n }
      for vi in 0..<lim {
        out[vi] = out[vi] + deltas[vi].scale(w)
      }
    }
  }
  for vi in 0..<n {
    out[vi] = out[vi].normalize_or(base[vi])
  }
  out
}

///|
/// Transforms a vertex normal using Dual Quaternion Skinning (DQS).
pub fn dqs_skin_normal(
  normal : @moonmath.Vec3,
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
  let mut ref_set = false
  let mut ref_q = @moonmath.Quat::identity()
  for i in 0..<n {
    let w = weights[i]
    let ji = joints[i]
    if w > 0.0F && ji >= 0 && ji < palette.length() {
      let r = palette[ji].real
      let sign = if !ref_set {
        ref_set = true
        ref_q = r
        1.0F
      } else if ref_q.x * r.x + ref_q.y * r.y + ref_q.z * r.z + ref_q.w * r.w <
        0.0F {
        -1.0F
      } else {
        1.0F
      }
      let ws = w * sign
      rx = rx + r.x * ws
      ry = ry + r.y * ws
      rz = rz + r.z * ws
      rw = rw + r.w * ws
    }
  }
  if !ref_set {
    return normal
  }
  let q = @moonmath.Quat::new(rx, ry, rz, rw).normalize()
  let rv = @moonmath.Vec3::new(q.x, q.y, q.z)
  let rotated = normal +
    rv.cross(rv.cross(normal) + normal.scale(q.w)).scale(2.0F)
  rotated.normalize_or(normal)
}
