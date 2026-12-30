// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Linear float HDR framebuffer (RGBA32F CPU reference matching GPU `Rgba16float`).
pub struct HdrBuffer {
  width : Int32
  height : Int32
  pixels : Array[Float]
}

///|
/// Creates an HDR buffer initialised to zero radiance.
pub fn HdrBuffer::new(width : Int32, height : Int32) -> HdrBuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  { width: w, height: h, pixels: Array::make(w * h * 4, 0.0F), }
}

///|
/// Writes one linear HDR RGBA pixel at `(x, y)`.
pub fn HdrBuffer::set_pixel(
  self : HdrBuffer,
  x : Int32,
  y : Int32,
  r : Float,
  g : Float,
  b : Float,
  a : Float,
) -> Unit {
  if x >= 0 && x < self.width && y >= 0 && y < self.height {
    let i = (y * self.width + x) * 4
    self.pixels[i] = r
    self.pixels[i + 1] = g
    self.pixels[i + 2] = b
    self.pixels[i + 3] = a
  }
}

///|
/// Reads one linear HDR RGBA pixel at `(x, y)` with edge clamping.
pub fn HdrBuffer::get_pixel(
  self : HdrBuffer,
  x : Int32,
  y : Int32,
) -> (Float, Float, Float, Float) {
  let cx = if x < 0 { 0 } else if x >= self.width { self.width - 1 } else { x }
  let cy = if y < 0 {
    0
  } else if y >= self.height {
    self.height - 1
  } else {
    y
  }
  let i = (cy * self.width + cx) * 4
  (self.pixels[i], self.pixels[i + 1], self.pixels[i + 2], self.pixels[i + 3])
}

///|
/// Dual-Kawase 5-tap half-resolution downsample pass over linear HDR pixels.
pub fn dual_kawase_downsample(src : HdrBuffer) -> HdrBuffer {
  let nw = if src.width > 1 { src.width / 2 } else { 1 }
  let nh = if src.height > 1 { src.height / 2 } else { 1 }
  let dst = HdrBuffer::new(nw, nh)
  for y in 0..<nh {
    for x in 0..<nw {
      let sx = x * 2
      let sy = y * 2
      let (cr, cg, cb, ca) = src.get_pixel(sx, sy)
      let (r0, g0, b0, a0) = src.get_pixel(sx - 1, sy - 1)
      let (r1, g1, b1, a1) = src.get_pixel(sx + 1, sy - 1)
      let (r2, g2, b2, a2) = src.get_pixel(sx - 1, sy + 1)
      let (r3, g3, b3, a3) = src.get_pixel(sx + 1, sy + 1)
      dst.set_pixel(
        x,
        y,
        (cr * 4.0F + r0 + r1 + r2 + r3) * 0.125F,
        (cg * 4.0F + g0 + g1 + g2 + g3) * 0.125F,
        (cb * 4.0F + b0 + b1 + b2 + b3) * 0.125F,
        (ca * 4.0F + a0 + a1 + a2 + a3) * 0.125F,
      )
    }
  }
  dst
}

///|
/// Dual-Kawase tent-filter upsample pass doubling buffer dimensions.
pub fn dual_kawase_upsample(
  src : HdrBuffer,
  target_w : Int32,
  target_h : Int32,
) -> HdrBuffer {
  let dst = HdrBuffer::new(target_w, target_h)
  let scale_x = Float::from_int(src.width) / Float::from_int(dst.width)
  let scale_y = Float::from_int(src.height) / Float::from_int(dst.height)
  for y in 0..<dst.height {
    for x in 0..<dst.width {
      let sx = (Float::from_int(x) * scale_x).to_int()
      let sy = (Float::from_int(y) * scale_y).to_int()
      let (l, lg, lb, la) = src.get_pixel(sx - 1, sy)
      let (r, rg, rb, ra) = src.get_pixel(sx + 1, sy)
      let (t, tg, tb, ta) = src.get_pixel(sx, sy - 1)
      let (b, bg, bb, ba) = src.get_pixel(sx, sy + 1)
      let (c, cg, cb, ca) = src.get_pixel(sx, sy)
      dst.set_pixel(
        x,
        y,
        (c * 4.0F + l + r + t + b) * 0.125F,
        (cg * 4.0F + lg + rg + tg + bg) * 0.125F,
        (cb * 4.0F + lb + rb + tb + bb) * 0.125F,
        (ca * 4.0F + la + ra + ta + ba) * 0.125F,
      )
    }
  }
  dst
}

///|
/// Resolves an HDR linear buffer to tightly-packed RGBA8 using exposure and `ToneMapOperator`.
pub fn HdrBuffer::tonemap_to_rgba8(
  self : HdrBuffer,
  op : ToneMapOperator,
  exposure~ : Float = 1.0F,
) -> Bytes {
  let n = self.width * self.height
  let buf = FixedArray::make(n * 4, b'\x00')
  for i in 0..<n {
    let base = i * 4
    let r = tonemap_channel(self.pixels[base] * exposure, op)
    let g = tonemap_channel(self.pixels[base + 1] * exposure, op)
    let b = tonemap_channel(self.pixels[base + 2] * exposure, op)
    let a = clamp01(self.pixels[base + 3])
    buf[base] = clamp_byte(r * 255.0F)
    buf[base + 1] = clamp_byte(g * 255.0F)
    buf[base + 2] = clamp_byte(b * 255.0F)
    buf[base + 3] = clamp_byte(a * 255.0F)
  }
  bytes_from_fixedarray(buf)
}

///|
/// Simple ground-truth ambient occlusion horizon estimator returning visibility in `[0, 1]`.
pub fn gtao_horizon_factor(
  center_depth : Float,
  neighbor_depths : Array[Float],
  radius : Float,
) -> Float {
  if neighbor_depths.is_empty() {
    return 1.0F
  }
  let safe_r = if radius > 1.0e-4F { radius } else { 1.0e-4F }
  let mut occluded = 0.0F
  for d in neighbor_depths {
    let delta = center_depth - d
    if delta > 0.0F {
      let falloff = clamp01(1.0F - delta / safe_r)
      occluded = occluded + (1.0F - falloff * 0.5F) * 0.5F
    }
  }
  let ao = 1.0F - occluded / Float::from_int(neighbor_depths.length())
  clamp01(ao)
}
