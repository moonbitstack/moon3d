// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn clamp_byte(v : Float) -> Byte {
  let iv = if v < 0.0F {
    0
  } else if v > 255.0F {
    255
  } else {
    (v + 0.5F).to_int()
  }
  iv.to_byte()
}

///|
/// On JavaScript, `FixedArray[Byte]` is a plain Array of numbers while `Bytes`
/// is a Uint8Array; the built-in copy is a checked scalar loop, so for frames
/// of a few million pixels it is worth handing the conversion to the host.
#cfg(target="js")
extern "js" fn bytes_from_fixedarray(arr : FixedArray[Byte]) -> Bytes =
  #| (a) => Uint8Array.from(a)

///|
#cfg(not(target="js"))
fn bytes_from_fixedarray(arr : FixedArray[Byte]) -> Bytes {
  Bytes::from_array(arr)
}

///|
/// Open post-processing pass contract operating on tightly-packed RGBA8 buffers.
pub(open) trait PostPass {
  fn name(Self) -> String
  fn apply(Self, width : Int32, height : Int32, rgba : Bytes) -> Bytes
}

///|
/// Tone mapping operator.
#derive(Eq, @debug.Debug)
pub(all) enum ToneMapOperator {
  Reinhard
  AcesFilmic
}

///|
/// Exposure + HDR-to-LDR tone mapping pass.
#derive(Eq, @debug.Debug)
pub(all) struct ToneMapPass {
  operator : ToneMapOperator
  exposure : Float
}

///|
/// Creates an exposure and tone-mapping pass using Reinhard or ACES filmic.
pub fn ToneMapPass::new(
  operator~ : ToneMapOperator = ToneMapOperator::AcesFilmic,
  exposure~ : Float = 1.0F,
) -> ToneMapPass {
  { operator, exposure, }
}

///|
fn tonemap_channel(x : Float, op : ToneMapOperator) -> Float {
  match op {
    Reinhard => x / (1.0F + x)
    AcesFilmic => {
      let a = 2.51F
      let b = 0.03F
      let c = 2.43F
      let d = 0.59F
      let e = 0.14F
      let num = x * (a * x + b)
      let den = x * (c * x + d) + e
      let v = num / den
      if v < 0.0F {
        0.0F
      } else if v > 1.0F {
        1.0F
      } else {
        v
      }
    }
  }
}

///|
pub impl PostPass for ToneMapPass with fn name(_self) {
  "tonemap"
}

///|
pub impl PostPass for ToneMapPass with fn apply(self, width, height, rgba) {
  let expected = width * height * 4
  if rgba.length() < expected {
    return rgba
  }
  // An 8-bit input lands on one of 256 values, so the whole exposure and
  // operator chain folds into a lookup table built once per pass.
  let lut = FixedArray::make(256, b'\x00')
  for v in 0..<256 {
    let x = Float::from_int(v) / 255.0F * self.exposure
    lut[v] = clamp_byte(tonemap_channel(x, self.operator) * 255.0F)
  }
  let buf = FixedArray::make(expected, b'\x00')
  for i = 0; i < width * height; i = i + 1 {
    let base = i * 4
    buf.unsafe_set(base, lut.unsafe_get(rgba.unsafe_get(base).to_int()))
    buf.unsafe_set(base + 1, lut.unsafe_get(rgba.unsafe_get(base + 1).to_int()))
    buf.unsafe_set(base + 2, lut.unsafe_get(rgba.unsafe_get(base + 2).to_int()))
    buf.unsafe_set(base + 3, rgba.unsafe_get(base + 3))
  }
  bytes_from_fixedarray(buf)
}

///|
/// Separable highlight bloom pass.
#derive(Eq, @debug.Debug)
pub(all) struct BloomPass {
  threshold : Float
  intensity : Float
}

///|
/// Creates a separable highlight bloom pass with a threshold and intensity.
pub fn BloomPass::new(
  threshold~ : Float = 0.75F,
  intensity~ : Float = 0.35F,
) -> BloomPass {
  { threshold, intensity, }
}

///|
pub impl PostPass for BloomPass with fn name(_self) {
  "bloom"
}

///|

///|
/// One border pixel of the bloom box filter, where the window is clipped.
fn bloom_border_pixel(
  bright : FixedArray[Float],
  rgba : Bytes,
  out : FixedArray[Byte],
  width : Int32,
  height : Int32,
  x : Int32,
  y : Int32,
  intensity : Float,
) -> Unit {
  let y0 = if y > 0 { y - 1 } else { 0 }
  let y1 = if y + 1 < height { y + 1 } else { height - 1 }
  let x0 = if x > 0 { x - 1 } else { 0 }
  let x1 = if x + 1 < width { x + 1 } else { width - 1 }
  let mut sr = 0.0F
  let mut sg = 0.0F
  let mut sb = 0.0F
  let mut cnt = 0
  for ny in y0..<=y1 {
    for nx in x0..<=x1 {
      let nidx = (ny * width + nx) * 3
      sr = sr + bright.unsafe_get(nidx)
      sg = sg + bright.unsafe_get(nidx + 1)
      sb = sb + bright.unsafe_get(nidx + 2)
      cnt = cnt + 1
    }
  }
  let k = intensity * 255.0F / Float::from_int(cnt)
  let base = (y * width + x) * 4
  out.unsafe_set(
    base,
    clamp_byte(Float::from_int(rgba.unsafe_get(base).to_int()) + sr * k),
  )
  out.unsafe_set(
    base + 1,
    clamp_byte(Float::from_int(rgba.unsafe_get(base + 1).to_int()) + sg * k),
  )
  out.unsafe_set(
    base + 2,
    clamp_byte(Float::from_int(rgba.unsafe_get(base + 2).to_int()) + sb * k),
  )
  out.unsafe_set(base + 3, rgba.unsafe_get(base + 3))
}

///|
pub impl PostPass for BloomPass with fn apply(self, width, height, rgba) {
  let expected = width * height * 4
  if rgba.length() < expected || width <= 0 || height <= 0 {
    return rgba
  }
  let bright = FixedArray::make(width * height * 3, 0.0F)
  let inv_range = 1.0F / (1.0F - self.threshold + 1.0e-4F)
  for y = 0; y < height; y = y + 1 {
    for x = 0; x < width; x = x + 1 {
      let idx = y * width + x
      let base = idx * 4
      let r = Float::from_int(rgba.unsafe_get(base).to_int()) / 255.0F
      let g = Float::from_int(rgba.unsafe_get(base + 1).to_int()) / 255.0F
      let b = Float::from_int(rgba.unsafe_get(base + 2).to_int()) / 255.0F
      let lum = 0.2126F * r + 0.7152F * g + 0.0722F * b
      if lum > self.threshold {
        let scale = (lum - self.threshold) * inv_range
        bright.unsafe_set(idx * 3, r * scale)
        bright.unsafe_set(idx * 3 + 1, g * scale)
        bright.unsafe_set(idx * 3 + 2, b * scale)
      }
    }
  }
  let out = FixedArray::make(expected, b'\x00')
  let k9 = self.intensity * 255.0F / 9.0F
  let row3 = width * 3
  // Interior: a fixed 3x3 window needs no bounds checks or count tracking.
  if width >= 3 && height >= 3 {
    for y = 1; y < height - 1; y = y + 1 {
      let mid3 = y * row3
      let up3 = mid3 - row3
      let dn3 = mid3 + row3
      let drow = y * width
      for x = 1; x < width - 1; x = x + 1 {
        let m = mid3 + x * 3
        let u = up3 + x * 3
        let d = dn3 + x * 3
        let sr = bright.unsafe_get(u - 3) +
          bright.unsafe_get(u) +
          bright.unsafe_get(u + 3) +
          bright.unsafe_get(m - 3) +
          bright.unsafe_get(m) +
          bright.unsafe_get(m + 3) +
          bright.unsafe_get(d - 3) +
          bright.unsafe_get(d) +
          bright.unsafe_get(d + 3)
        let sg = bright.unsafe_get(u - 2) +
          bright.unsafe_get(u + 1) +
          bright.unsafe_get(u + 4) +
          bright.unsafe_get(m - 2) +
          bright.unsafe_get(m + 1) +
          bright.unsafe_get(m + 4) +
          bright.unsafe_get(d - 2) +
          bright.unsafe_get(d + 1) +
          bright.unsafe_get(d + 4)
        let sb = bright.unsafe_get(u - 1) +
          bright.unsafe_get(u + 2) +
          bright.unsafe_get(u + 5) +
          bright.unsafe_get(m - 1) +
          bright.unsafe_get(m + 2) +
          bright.unsafe_get(m + 5) +
          bright.unsafe_get(d - 1) +
          bright.unsafe_get(d + 2) +
          bright.unsafe_get(d + 5)
        let base = (drow + x) * 4
        out.unsafe_set(
          base,
          clamp_byte(Float::from_int(rgba.unsafe_get(base).to_int()) + sr * k9),
        )
        out.unsafe_set(
          base + 1,
          clamp_byte(
            Float::from_int(rgba.unsafe_get(base + 1).to_int()) + sg * k9,
          ),
        )
        out.unsafe_set(
          base + 2,
          clamp_byte(
            Float::from_int(rgba.unsafe_get(base + 2).to_int()) + sb * k9,
          ),
        )
        out.unsafe_set(base + 3, rgba.unsafe_get(base + 3))
      }
    }
  }
  // Border strip: clipped windows count only the neighbours that exist.
  for x = 0; x < width; x = x + 1 {
    bloom_border_pixel(bright, rgba, out, width, height, x, 0, self.intensity)
    if height > 1 {
      bloom_border_pixel(
        bright,
        rgba,
        out,
        width,
        height,
        x,
        height - 1,
        self.intensity,
      )
    }
  }
  for y = 1; y < height - 1; y = y + 1 {
    bloom_border_pixel(bright, rgba, out, width, height, 0, y, self.intensity)
    if width > 1 {
      bloom_border_pixel(
        bright,
        rgba,
        out,
        width,
        height,
        width - 1,
        y,
        self.intensity,
      )
    }
  }
  bytes_from_fixedarray(out)
}

///|
/// Fast Approximate Anti-Aliasing pass on luminance edges.
#derive(Eq, @debug.Debug)
pub(all) struct FxaaPass {
  edge_threshold : Float
}

///|
/// Creates an FXAA pass blending pixels along luma edges below `edge_threshold`.
pub fn FxaaPass::new(edge_threshold~ : Float = 0.125F) -> FxaaPass {
  { edge_threshold, }
}

///|
pub impl PostPass for FxaaPass with fn name(_self) {
  "fxaa"
}

///|
fn fxaa_luma(rgba : Bytes, idx : Int32) -> Float {
  let b = idx * 4
  (
    0.299F * Float::from_int(rgba.unsafe_get(b).to_int()) +
    0.587F * Float::from_int(rgba.unsafe_get(b + 1).to_int()) +
    0.114F * Float::from_int(rgba.unsafe_get(b + 2).to_int())
  ) /
  255.0F
}

///|
pub impl PostPass for FxaaPass with fn apply(self, width, height, rgba) {
  let expected = width * height * 4
  if rgba.length() < expected || width < 3 || height < 3 {
    return rgba
  }
  let out = FixedArray::make(expected, b'\x00')
  for i = 0; i < expected; i = i + 1 {
    out.unsafe_set(i, rgba.unsafe_get(i))
  }
  for y = 1; y < height - 1; y = y + 1 {
    let row = y * width
    for x = 1; x < width - 1; x = x + 1 {
      let c = row + x
      let lc = fxaa_luma(rgba, c)
      let ln = fxaa_luma(rgba, c - width)
      let ls = fxaa_luma(rgba, c + width)
      let lw = fxaa_luma(rgba, c - 1)
      let le = fxaa_luma(rgba, c + 1)
      let lmin = @cmp.minimum(
        lc,
        @cmp.minimum(@cmp.minimum(ln, ls), @cmp.minimum(lw, le)),
      )
      let lmax = @cmp.maximum(
        lc,
        @cmp.maximum(@cmp.maximum(ln, ls), @cmp.maximum(lw, le)),
      )
      if lmax - lmin > self.edge_threshold {
        let base = c * 4
        for ch = 0; ch < 3; ch = ch + 1 {
          let avg = (
              rgba.unsafe_get(base + ch).to_int() * 2 +
              rgba.unsafe_get((c - width) * 4 + ch).to_int() +
              rgba.unsafe_get((c + width) * 4 + ch).to_int() +
              rgba.unsafe_get((c - 1) * 4 + ch).to_int() +
              rgba.unsafe_get((c + 1) * 4 + ch).to_int()
            ) /
            6
          out.unsafe_set(base + ch, avg.to_byte())
        }
      }
    }
  }
  bytes_from_fixedarray(out)
}

///|
/// Ordered post-processing pipeline stack.
pub struct PostStack {
  passes : Array[&PostPass]
}

///|
/// Creates an empty stack of post-processing passes.
pub fn PostStack::new() -> PostStack {
  { passes: [], }
}

///|
/// Appends a pass to the end of the stack.
pub fn PostStack::push(self : PostStack, pass : &PostPass) -> Unit {
  self.passes.push(pass)
}

///|
/// Number of passes in the stack.
pub fn PostStack::len(self : PostStack) -> Int32 {
  self.passes.length()
}

///|
/// Runs every pass in order over a tightly packed RGBA8 buffer and returns the result.
pub fn PostStack::run(
  self : PostStack,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bytes {
  let mut cur = rgba
  for p in self.passes {
    cur = p.apply(width, height, cur)
  }
  cur
}
