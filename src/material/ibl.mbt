// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// L2 spherical harmonics irradiance environment for Image-Based Lighting (IBL).
#derive(Eq, @debug.Debug)
pub(all) struct IblEnv {
  coeffs : FixedArray[@moonmath.Vec3]
  intensity : Float
}

///|
/// Creates a uniform ambient IBL environment from a single linear RGB colour.
pub fn IblEnv::uniform(
  color : @moonmath.Vec3,
  intensity~ : Float = 1.0F,
) -> IblEnv {
  let coeffs = FixedArray::make(9, @moonmath.Vec3::zero())
  // SH0 constant basis Y_00 = 0.282095; scale so eval_irradiance returns `color * intensity`.
  coeffs[0] = color.scale(1.0F / 0.282095F)
  { coeffs, intensity, }
}

///|
/// Creates a sky-to-ground hemisphere gradient IBL environment.
pub fn IblEnv::hemisphere(
  sky : @moonmath.Vec3,
  ground : @moonmath.Vec3,
  intensity~ : Float = 1.0F,
) -> IblEnv {
  let coeffs = FixedArray::make(9, @moonmath.Vec3::zero())
  let avg = (sky + ground).scale(0.5F)
  let diff = (sky - ground).scale(0.5F)
  coeffs[0] = avg.scale(1.0F / 0.282095F)
  coeffs[2] = diff.scale(1.0F / 0.488603F)
  { coeffs, intensity, }
}

///|
/// Evaluates L2 spherical harmonics diffuse irradiance along unit normal `n`.
pub fn IblEnv::eval_irradiance(
  self : IblEnv,
  normal : @moonmath.Vec3,
) -> @moonmath.Vec3 {
  let n = normal.normalize_or(@moonmath.Vec3::unit_y())
  let x = n.x
  let y = n.y
  let z = n.z
  let c = self.coeffs
  let sum = c[0].scale(0.282095F) +
    c[1].scale(0.488603F * z) +
    c[2].scale(0.488603F * y) +
    c[3].scale(0.488603F * x) +
    c[4].scale(1.092548F * x * y) +
    c[5].scale(1.092548F * y * z) +
    c[6].scale(0.315392F * (3.0F * y * y - 1.0F)) +
    c[7].scale(1.092548F * x * z) +
    c[8].scale(0.546274F * (x * x - z * z))
  let safe = @moonmath.Vec3::new(
    if sum.x < 0.0F {
      0.0F
    } else {
      sum.x
    },
    if sum.y < 0.0F {
      0.0F
    } else {
      sum.y
    },
    if sum.z < 0.0F {
      0.0F
    } else {
      sum.z
    },
  )
  safe.scale(self.intensity)
}

///|
/// Analytical Split-Sum environment BRDF approximation returning `(scale, bias)`.
pub fn env_brdf_approx(ndv : Float, roughness : Float) -> (Float, Float) {
  let r = clamp01(roughness)
  let n = clamp01(ndv)
  let c0x = -1.0F
  let c0y = -0.0275F
  let c0z = -0.572F
  let c0w = 0.022F
  let c1x = 1.0F
  let c1y = 0.0425F
  let c1z = 1.04F
  let c1w = -0.04F
  let rx = r * c0x + c1x
  let ry = r * c0y + c1y
  let rz = r * c0z + c1z
  let rw = r * c0w + c1w
  let a004 = Float::from_double(@math.pow(2.0, -9.28 * n.to_double()))
  let min_term = if rx * rx < a004 { rx * rx } else { a004 }
  let ab_x = min_term * rx + rz
  let ab_y = ry * 1.0F + rw
  let s = clamp01(-1.04F * ab_x + 1.04F + ab_y)
  let b = clamp01(ab_y + 0.04F)
  (s, b)
}

///|
/// Packs L2 spherical harmonics coefficients into 9 `vec4<f32>` uniform slots (36 floats).
pub fn IblEnv::pack_sh_uniforms(self : IblEnv) -> Array[Float] {
  let out : Array[Float] = Array(capacity=36)
  for i in 0..<9 {
    let c = self.coeffs[i].scale(self.intensity)
    out.push(c.x)
    out.push(c.y)
    out.push(c.z)
    out.push(0.0F)
  }
  out
}
