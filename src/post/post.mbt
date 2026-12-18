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
  let buf = FixedArray::make(expected, b'\x00')
  for i = 0; i < width * height; i = i + 1 {
    let base = i * 4
    let r = Float::from_int(rgba[base].to_int()) / 255.0F * self.exposure
    let g = Float::from_int(rgba[base + 1].to_int()) / 255.0F * self.exposure
    let b = Float::from_int(rgba[base + 2].to_int()) / 255.0F * self.exposure
    buf[base] = clamp_byte(tonemap_channel(r, self.operator) * 255.0F)
    buf[base + 1] = clamp_byte(tonemap_channel(g, self.operator) * 255.0F)
    buf[base + 2] = clamp_byte(tonemap_channel(b, self.operator) * 255.0F)
    buf[base + 3] = rgba[base + 3]
  }
  Bytes::from_array(buf)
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
pub impl PostPass for BloomPass with fn apply(self, width, height, rgba) {
  let expected = width * height * 4
  if rgba.length() < expected || width <= 0 || height <= 0 {
    return rgba
  }
  let bright = FixedArray::make(width * height * 3, 0.0F)
  for y = 0; y < height; y = y + 1 {
    for x = 0; x < width; x = x + 1 {
      let idx = y * width + x
      let base = idx * 4
      let r = Float::from_int(rgba[base].to_int()) / 255.0F
      let g = Float::from_int(rgba[base + 1].to_int()) / 255.0F
      let b = Float::from_int(rgba[base + 2].to_int()) / 255.0F
      let lum = 0.2126F * r + 0.7152F * g + 0.0722F * b
      if lum > self.threshold {
        let scale = (lum - self.threshold) / (1.0F - self.threshold + 1.0e-4F)
        bright[idx * 3] = r * scale
        bright[idx * 3 + 1] = g * scale
        bright[idx * 3 + 2] = b * scale
      }
    }
  }
  let out = FixedArray::make(expected, b'\x00')
  for y = 0; y < height; y = y + 1 {
    for x = 0; x < width; x = x + 1 {
      let mut sr = 0.0F
      let mut sg = 0.0F
      let mut sb = 0.0F
      let mut cnt = 0
      for dy = -1; dy <= 1; dy = dy + 1 {
        let ny = y + dy
        if ny >= 0 && ny < height {
          for dx = -1; dx <= 1; dx = dx + 1 {
            let nx = x + dx
            if nx >= 0 && nx < width {
              let nidx = (ny * width + nx) * 3
              sr = sr + bright[nidx]
              sg = sg + bright[nidx + 1]
              sb = sb + bright[nidx + 2]
              cnt = cnt + 1
            }
          }
        }
      }
      let inv = self.intensity / Float::from_int(cnt)
      let base = (y * width + x) * 4
      out[base] = clamp_byte(
        Float::from_int(rgba[base].to_int()) + sr * inv * 255.0F,
      )
      out[base + 1] = clamp_byte(
        Float::from_int(rgba[base + 1].to_int()) + sg * inv * 255.0F,
      )
      out[base + 2] = clamp_byte(
        Float::from_int(rgba[base + 2].to_int()) + sb * inv * 255.0F,
      )
      out[base + 3] = rgba[base + 3]
    }
  }
  Bytes::from_array(out)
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
pub impl PostPass for FxaaPass with fn apply(self, width, height, rgba) {
  let expected = width * height * 4
  if rgba.length() < expected || width < 3 || height < 3 {
    return rgba
  }
  let out = FixedArray::make(expected, b'\x00')
  for i = 0; i < expected; i = i + 1 {
    out[i] = rgba[i]
  }
  let lum = fn(idx : Int32) -> Float {
    let b = idx * 4
    (
      0.299F * Float::from_int(rgba[b].to_int()) +
      0.587F * Float::from_int(rgba[b + 1].to_int()) +
      0.114F * Float::from_int(rgba[b + 2].to_int())
    ) /
    255.0F
  }
  for y = 1; y < height - 1; y = y + 1 {
    for x = 1; x < width - 1; x = x + 1 {
      let c = y * width + x
      let lc = lum(c)
      let ln = lum(c - width)
      let ls = lum(c + width)
      let lw = lum(c - 1)
      let le = lum(c + 1)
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
              rgba[base + ch].to_int() * 2 +
              rgba[(c - width) * 4 + ch].to_int() +
              rgba[(c + width) * 4 + ch].to_int() +
              rgba[(c - 1) * 4 + ch].to_int() +
              rgba[(c + 1) * 4 + ch].to_int()
            ) /
            6
          out[base + ch] = avg.to_byte()
        }
      }
    }
  }
  Bytes::from_array(out)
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
