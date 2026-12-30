// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Tone mapping operator.
#derive(Eq, @debug.Debug)
pub(all) enum ToneMapOperator {
  Reinhard
  AcesFilmic
  AgX
  KhronosPbrNeutral
}

///|
/// Exposure + HDR-to-LDR tone mapping pass.
#derive(Eq, @debug.Debug)
pub(all) struct ToneMapPass {
  operator : ToneMapOperator
  exposure : Float
}

///|
/// Creates an exposure and tone-mapping pass.
pub fn ToneMapPass::new(
  operator~ : ToneMapOperator = ToneMapOperator::AcesFilmic,
  exposure~ : Float = 1.0F,
) -> ToneMapPass {
  { operator, exposure, }
}

///|
fn clamp01(v : Float) -> Float {
  if v < 0.0F {
    0.0F
  } else if v > 1.0F {
    1.0F
  } else {
    v
  }
}

///|
/// Scalar tone mapping curve mapping linear HDR channel values into [0, 1].
pub fn tonemap_channel(x : Float, op : ToneMapOperator) -> Float {
  let v = match op {
    Reinhard => x / (1.0F + x)
    AcesFilmic => {
      let a = 2.51F
      let b = 0.03F
      let c = 2.43F
      let d = 0.59F
      let e = 0.14F
      x * (a * x + b) / (x * (c * x + d) + e)
    }
    AgX => {
      // Simplified AgX contrast sigmoid operating on log-encoded luminance.
      let safe = if x < 1.0e-5F { 1.0e-5F } else { x }
      let log_x = @math.log2(safe.to_double())
      let norm = clamp01(Float::from_double((log_x + 12.47393) / 16.5))
      let x2 = norm * norm
      let x4 = x2 * x2
      15.5F * x4 * x2 -
      40.14F * x4 * norm +
      31.96F * x4 -
      6.868F * x2 * norm +
      0.4298F * x2 +
      0.1191F * norm -
      0.00232F
    }
    KhronosPbrNeutral => {
      let start = 0.76F
      if x < start {
        x
      } else {
        let d = 1.0F - start
        1.0F - d * d / (x + d - start)
      }
    }
  }
  clamp01(v)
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
