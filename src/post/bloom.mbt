// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
