// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A single 3D Gaussian primitive for real-time radiance field splatting (3DGS).
#derive(Eq, @debug.Debug)
pub(all) struct Gaussian {
  position : @moonmath.Vec3
  scale : @moonmath.Vec3
  rotation : @moonmath.Quat
  opacity : Float
  sh_dc : @moonmath.Vec3
}

///|
/// Creates a 3D Gaussian primitive with clamped non-negative scale and unit rotation.
pub fn Gaussian::new(
  position : @moonmath.Vec3,
  scale~ : @moonmath.Vec3 = @moonmath.Vec3::splat(0.1F),
  rotation~ : @moonmath.Quat = @moonmath.Quat::identity(),
  opacity~ : Float = 1.0F,
  sh_dc~ : @moonmath.Vec3 = @moonmath.Vec3::splat(0.0F),
) -> Gaussian {
  let sx = if scale.x > 1.0e-5F { scale.x } else { 1.0e-5F }
  let sy = if scale.y > 1.0e-5F { scale.y } else { 1.0e-5F }
  let sz = if scale.z > 1.0e-5F { scale.z } else { 1.0e-5F }
  let rot = if rotation.length_squared() > 1.0e-12F {
    rotation.normalize()
  } else {
    @moonmath.Quat::identity()
  }
  let op = if opacity < 0.0F {
    0.0F
  } else if opacity > 1.0F {
    1.0F
  } else {
    opacity
  }
  {
    position,
    scale: @moonmath.Vec3::new(sx, sy, sz),
    rotation: rot,
    opacity: op,
    sh_dc,
  }
}

///|
/// Evaluates the degree-0 spherical harmonics base linear RGB colour (`0.5 + C0 * sh_dc`).
pub fn Gaussian::dc_color(self : Gaussian) -> @moonmath.Vec3 {
  let c0 = 0.28209479F
  let clamp01 = fn(v : Float) {
    if v < 0.0F {
      0.0F
    } else if v > 1.0F {
      1.0F
    } else {
      v
    }
  }
  @moonmath.Vec3::new(
    clamp01(0.5F + c0 * self.sh_dc.x),
    clamp01(0.5F + c0 * self.sh_dc.y),
    clamp01(0.5F + c0 * self.sh_dc.z),
  )
}

///|
/// Collection of 3D Gaussians with a precomputed local bounding box.
#derive(Eq, @debug.Debug)
pub(all) struct SplatCloud {
  gaussians : Array[Gaussian]
  bounds : @moonmath.Aabb3
}

///|
/// Builds a `SplatCloud` from an array of Gaussians and computes its AABB.
pub fn SplatCloud::new(gaussians : Array[Gaussian]) -> SplatCloud {
  let pts = FixedArray::makei(gaussians.length(), fn(i) {
    gaussians[i].position
  })
  let bounds = match @moonmath.Aabb3::from_points(pts) {
    Some(b) => b
    None => @moonmath.Aabb3::empty()
  }
  { gaussians, bounds, }
}

///|
/// Number of Gaussians in the cloud.
pub fn SplatCloud::len(self : SplatCloud) -> Int32 {
  self.gaussians.length()
}

///|
fn read_f32_le(data : BytesView, offset : Int32) -> Float {
  let b0 = data[offset].to_int().reinterpret_as_uint()
  let b1 = data[offset + 1].to_int().reinterpret_as_uint()
  let b2 = data[offset + 2].to_int().reinterpret_as_uint()
  let b3 = data[offset + 3].to_int().reinterpret_as_uint()
  let bits = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
  Float::reinterpret_from_uint(bits)
}

///|
/// Sans-I/O parser for the compact 32-byte-per-splat binary `.splat` format:
/// `[f32x3 pos][f32x3 scale][u8x4 rgba][u8x4 rot_quant]`.
pub fn SplatCloud::from_splat_bytes(data : BytesView) -> SplatCloud {
  let stride = 32
  let count = data.length() / stride
  let out : Array[Gaussian] = Array(capacity=count)
  let c0 = 0.28209479F
  for i in 0..<count {
    let base = i * stride
    let px = read_f32_le(data, base)
    let py = read_f32_le(data, base + 4)
    let pz = read_f32_le(data, base + 8)
    let sx = read_f32_le(data, base + 12)
    let sy = read_f32_le(data, base + 16)
    let sz = read_f32_le(data, base + 20)
    let r = Float::from_int(data[base + 24].to_int()) / 255.0F
    let g = Float::from_int(data[base + 25].to_int()) / 255.0F
    let b = Float::from_int(data[base + 26].to_int()) / 255.0F
    let a = Float::from_int(data[base + 27].to_int()) / 255.0F
    let qw = (Float::from_int(data[base + 28].to_int()) - 128.0F) / 128.0F
    let qx = (Float::from_int(data[base + 29].to_int()) - 128.0F) / 128.0F
    let qy = (Float::from_int(data[base + 30].to_int()) - 128.0F) / 128.0F
    let qz = (Float::from_int(data[base + 31].to_int()) - 128.0F) / 128.0F
    out.push(
      Gaussian::new(
        @moonmath.Vec3::new(px, py, pz),
        scale=@moonmath.Vec3::new(sx, sy, sz),
        rotation=@moonmath.Quat::new(qx, qy, qz, qw),
        opacity=a,
        sh_dc=@moonmath.Vec3::new(
          (r - 0.5F) / c0,
          (g - 0.5F) / c0,
          (b - 0.5F) / c0,
        ),
      ),
    )
  }
  SplatCloud::new(out)
}

///|
/// Encodes this `SplatCloud` into compact 32-byte-per-splat `.splat` binary bytes.
pub fn SplatCloud::to_splat_bytes(self : SplatCloud) -> Bytes {
  let stride = 32
  let buf = FixedArray::make(self.gaussians.length() * stride, b'\x00')
  let write_f32 = fn(off : Int32, v : Float) {
    let bits = v.reinterpret_as_uint()
    buf[off] = (bits & 0xFFU).to_byte()
    buf[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
    buf[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
    buf[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  let to_u8 = fn(v : Float) -> Byte {
    let iv = (v * 255.0F + 0.5F).to_int()
    if iv < 0 {
      b'\x00'
    } else if iv > 255 {
      b'\xFF'
    } else {
      iv.to_byte()
    }
  }
  let to_q8 = fn(v : Float) -> Byte {
    let iv = (v * 128.0F + 128.5F).to_int()
    if iv < 0 {
      b'\x00'
    } else if iv > 255 {
      b'\xFF'
    } else {
      iv.to_byte()
    }
  }
  for i in 0..<self.gaussians.length() {
    let g = self.gaussians[i]
    let base = i * stride
    write_f32(base, g.position.x)
    write_f32(base + 4, g.position.y)
    write_f32(base + 8, g.position.z)
    write_f32(base + 12, g.scale.x)
    write_f32(base + 16, g.scale.y)
    write_f32(base + 20, g.scale.z)
    let col = g.dc_color()
    buf[base + 24] = to_u8(col.x)
    buf[base + 25] = to_u8(col.y)
    buf[base + 26] = to_u8(col.z)
    buf[base + 27] = to_u8(g.opacity)
    buf[base + 28] = to_q8(g.rotation.w)
    buf[base + 29] = to_q8(g.rotation.x)
    buf[base + 30] = to_q8(g.rotation.y)
    buf[base + 31] = to_q8(g.rotation.z)
  }
  Bytes::from_array(buf)
}

///|
/// Evaluates a packed `Gaussian` colour as `@moonrgba.Color`.
pub fn Gaussian::rgba(self : Gaussian) -> @moonrgba.Color {
  let c = self.dc_color()
  let r = (c.x * 255.0F + 0.5F).to_int()
  let g = (c.y * 255.0F + 0.5F).to_int()
  let b = (c.z * 255.0F + 0.5F).to_int()
  @moonrgba.Color::rgb(r, g, b, alpha=self.opacity.to_double())
}
