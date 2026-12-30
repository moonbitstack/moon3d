// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// 1D colour ramp lookup table for stylised NPR toon shading.
#derive(Eq, @debug.Debug)
pub(all) struct RampLut {
  samples : Array[@moonmath.Vec3]
}

///|
/// Creates a stepped cel ramp LUT from an ordered list of linear RGB stops.
pub fn RampLut::new(samples : Array[@moonmath.Vec3]) -> RampLut {
  if samples.is_empty() {
    { samples: [@moonmath.Vec3::splat(0.2F), @moonmath.Vec3::splat(1.0F)], }
  } else {
    { samples, }
  }
}

///|
/// Samples the ramp linearly at `t` clamped to `[0, 1]`.
pub fn RampLut::sample(self : RampLut, t : Float) -> @moonmath.Vec3 {
  let n = self.samples.length()
  if n == 1 {
    return self.samples[0]
  }
  let tc = clamp01(t)
  let pos = tc * Float::from_int(n - 1)
  let i0 = pos.to_int()
  let i1 = if i0 + 1 < n { i0 + 1 } else { n - 1 }
  let frac = pos - Float::from_int(i0)
  self.samples[i0].lerp(self.samples[i1], frac)
}

///|
/// Computes view-space MatCap UV coordinates in `[0, 1]^2` from a view-space normal.
pub fn matcap_uv(view_normal : @moonmath.Vec3) -> @moonmath.Vec2 {
  let n = view_normal.normalize_or(@moonmath.Vec3::unit_z())
  @moonmath.Vec2::new(n.x * 0.5F + 0.5F, -n.y * 0.5F + 0.5F)
}

///|
/// Evaluates the Kajiya–Kay anisotropic hair specular highlight term.
pub fn kajiya_kay_specular(
  tangent : @moonmath.Vec3,
  half_vec : @moonmath.Vec3,
  power : Float,
) -> Float {
  let t = tangent.normalize_or(@moonmath.Vec3::unit_y())
  let h = half_vec.normalize_or(@moonmath.Vec3::unit_y())
  let tdh = t.dot(h)
  let sin_th = if 1.0F - tdh * tdh > 0.0F {
    (1.0F - tdh * tdh).sqrt()
  } else {
    0.0F
  }
  let p = if power > 1.0F { power } else { 1.0F }
  Float::from_double(@math.pow(sin_th.to_double(), p.to_double()))
}

///|
/// Evaluates a smooth SDF facial shadow factor in `[0, 1]` from head forward/right vectors
/// and horizontal light direction, eliminating harsh shadow-map seams across the nose.
pub fn sdf_face_shadow(
  head_forward : @moonmath.Vec3,
  head_right : @moonmath.Vec3,
  light_dir : @moonmath.Vec3,
  sdf_threshold : Float,
  softness~ : Float = 0.05F,
) -> Float {
  let f = head_forward.normalize_or(@moonmath.Vec3::unit_z())
  let r = head_right.normalize_or(@moonmath.Vec3::unit_x())
  let l = light_dir.normalize_or(@moonmath.Vec3::unit_z())
  let fl = (f.dot(l) + 1.0F) * 0.5F
  let rl = r.dot(l)
  let thresh = if rl >= 0.0F { sdf_threshold } else { 1.0F - sdf_threshold }
  let s = if softness > 1.0e-4F { softness } else { 1.0e-4F }
  let t = clamp01((fl - thresh + s) / (2.0F * s))
  t * t * (3.0F - 2.0F * t)
}

///|
/// Computes vertex-averaged smooth outline normals for crack-free inverted-hull outlines.
/// Vertices sharing the same position (within `eps`) receive the averaged unit normal.
pub fn smooth_outline_normals(
  positions : Array[@moonmath.Vec3],
  normals : Array[@moonmath.Vec3],
  eps~ : Float = 1.0e-4F,
) -> Array[@moonmath.Vec3] {
  let n = positions.length()
  let out : Array[@moonmath.Vec3] = Array(capacity=n)
  let eps2 = eps * eps
  for i in 0..<n {
    let pi = positions[i]
    let mut acc = @moonmath.Vec3::zero()
    for j in 0..<n {
      if (positions[j] - pi).length_squared() <= eps2 && j < normals.length() {
        acc = acc + normals[j]
      }
    }
    out.push(acc.normalize_or(@moonmath.Vec3::unit_y()))
  }
  out
}

///|
/// Packs this `RampLut` into a 1D RGBA8 texture buffer of `width` texels.
pub fn RampLut::pack_rgba8(self : RampLut, width~ : Int32 = 64) -> Bytes {
  let w = if width < 2 { 2 } else { width }
  let buf = FixedArray::make(w * 4, b'\x00')
  let to_byte = fn(v : Float) -> Byte {
    let iv = (clamp01(v) * 255.0F + 0.5F).to_int()
    if iv < 0 {
      b'\x00'
    } else if iv > 255 {
      b'\xFF'
    } else {
      iv.to_byte()
    }
  }
  for x in 0..<w {
    let t = Float::from_int(x) / Float::from_int(w - 1)
    let c = self.sample(t)
    let base = x * 4
    buf[base] = to_byte(c.x)
    buf[base + 1] = to_byte(c.y)
    buf[base + 2] = to_byte(c.z)
    buf[base + 3] = b'\xFF'
  }
  Bytes::from_array(buf)
}
