// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
