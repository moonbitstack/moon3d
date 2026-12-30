// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// McGuire–Bavoil Weighted Blended Order-Independent Transparency (WBOIT) buffer.
pub struct WboitBuffer {
  width : Int32
  height : Int32
  accum_r : Array[Float]
  accum_g : Array[Float]
  accum_b : Array[Float]
  accum_a : Array[Float]
  revealage : Array[Float]
}

///|
/// Creates an empty WBOIT accumulation and revealage buffer.
pub fn WboitBuffer::new(width : Int32, height : Int32) -> WboitBuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let n = w * h
  {
    width: w,
    height: h,
    accum_r: Array::make(n, 0.0F),
    accum_g: Array::make(n, 0.0F),
    accum_b: Array::make(n, 0.0F),
    accum_a: Array::make(n, 0.0F),
    revealage: Array::make(n, 1.0F),
  }
}

///|
/// Clears all accumulation buffers to zero and revealage to 1.
pub fn WboitBuffer::clear(self : WboitBuffer) -> Unit {
  let n = self.width * self.height
  for i in 0..<n {
    self.accum_r[i] = 0.0F
    self.accum_g[i] = 0.0F
    self.accum_b[i] = 0.0F
    self.accum_a[i] = 0.0F
    self.revealage[i] = 1.0F
  }
}

///|
/// Computes the McGuire–Bavoil depth/alpha weight function (Eq. 9).
pub fn wboit_weight(z : Float, alpha : Float) -> Float {
  let az = z.abs()
  let num = Float::from_double(@math.pow(az.to_double() / 5.0, 2.0)) +
    Float::from_double(@math.pow(az.to_double() / 200.0, 6.0))
  let w = alpha * (10.0F / (1.0e-5F + num))
  if w < 1.0e-2F {
    1.0e-2F
  } else if w > 3000.0F {
    3000.0F
  } else {
    w
  }
}

///|
/// Accumulates one transparent fragment at `(x, y)` in linear RGB with view depth `z`.
/// Order-independent: swapping the splat order of overlapping fragments gives the same result.
pub fn WboitBuffer::splat(
  self : WboitBuffer,
  x : Int32,
  y : Int32,
  color : @moonmath.Vec3,
  alpha : Float,
  z : Float,
) -> Unit {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return
  }
  let a = if alpha < 0.0F { 0.0F } else if alpha > 1.0F { 1.0F } else { alpha }
  let idx = y * self.width + x
  let w = wboit_weight(z, a)
  self.accum_r[idx] = self.accum_r[idx] + color.x * a * w
  self.accum_g[idx] = self.accum_g[idx] + color.y * a * w
  self.accum_b[idx] = self.accum_b[idx] + color.z * a * w
  self.accum_a[idx] = self.accum_a[idx] + a * w
  self.revealage[idx] = self.revealage[idx] * (1.0F - a)
}

///|
/// Resolves pixel `(x, y)` over an opaque linear RGB background colour.
pub fn WboitBuffer::resolve(
  self : WboitBuffer,
  x : Int32,
  y : Int32,
  background : @moonmath.Vec3,
) -> @moonmath.Vec3 {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return background
  }
  let idx = y * self.width + x
  let rev = self.revealage[idx]
  let aa = self.accum_a[idx]
  if aa <= 1.0e-5F {
    return background
  }
  let avg_r = self.accum_r[idx] / aa
  let avg_g = self.accum_g[idx] / aa
  let avg_b = self.accum_b[idx] / aa
  let inv = 1.0F - rev
  @moonmath.Vec3::new(
    avg_r * inv + background.x * rev,
    avg_g * inv + background.y * rev,
    avg_b * inv + background.z * rev,
  )
}

///|
/// Resolves a pixel as `@moonrgba.Color`.
pub fn WboitBuffer::resolve_color(
  self : WboitBuffer,
  x : Int32,
  y : Int32,
  background : @moonmath.Vec3,
) -> @moonrgba.Color {
  let v = self.resolve(x, y, background)
  let c = fn(f : Float) -> Int32 {
    let clamped = if f < 0.0F { 0.0F } else if f > 1.0F { 1.0F } else { f }
    (clamped * 255.0F + 0.5F).to_int()
  }
  @moonrgba.Color::rgb(c(v.x), c(v.y), c(v.z))
}
