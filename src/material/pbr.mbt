// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Filament-class multi-lobe physical material extending base metallic-roughness PBR
/// with clearcoat, transmission/IOR, sheen, anisotropy, subsurface scattering, and unlit mode.
#derive(@debug.Debug)
pub(all) struct ExtendedPbr {
  base : PbrMaterial
  clearcoat : Float
  clearcoat_roughness : Float
  transmission : Float
  ior : Float
  sheen_color : @moonrgba.Color
  sheen_roughness : Float
  anisotropy : Float
  subsurface : Float
  emissive_strength : Float
  unlit : Bool
}

///|
/// Creates an extended PBR material with safe physical parameter clamping.
pub fn ExtendedPbr::new(
  base~ : PbrMaterial = PbrMaterial::new(),
  clearcoat~ : Float = 0.0F,
  clearcoat_roughness~ : Float = 0.1F,
  transmission~ : Float = 0.0F,
  ior~ : Float = 1.5F,
  sheen_color~ : @moonrgba.Color = @moonrgba.Color::rgb(0, 0, 0),
  sheen_roughness~ : Float = 0.5F,
  anisotropy~ : Float = 0.0F,
  subsurface~ : Float = 0.0F,
  emissive_strength~ : Float = 1.0F,
  unlit~ : Bool = false,
) -> ExtendedPbr {
  {
    base,
    clearcoat: clamp01(clearcoat),
    clearcoat_roughness: if clearcoat_roughness < 0.04F {
      0.04F
    } else {
      clamp01(clearcoat_roughness)
    },
    transmission: clamp01(transmission),
    ior: if ior < 1.0F {
      1.0F
    } else if ior > 3.0F {
      3.0F
    } else {
      ior
    },
    sheen_color,
    sheen_roughness: if sheen_roughness < 0.04F {
      0.04F
    } else {
      clamp01(sheen_roughness)
    },
    anisotropy: if anisotropy < -1.0F {
      -1.0F
    } else if anisotropy > 1.0F {
      1.0F
    } else {
      anisotropy
    },
    subsurface: clamp01(subsurface),
    emissive_strength: if emissive_strength < 0.0F {
      0.0F
    } else {
      emissive_strength
    },
    unlit,
  }
}

///|
/// Evaluates the dielectric F0 reflectance from index of refraction `ior`.
pub fn ior_to_f0(ior : Float) -> Float {
  let r = (ior - 1.0F) / (ior + 1.0F)
  r * r
}

///|
/// Height-correlated Smith-GGX visibility term `V = G / (4 * ndv * ndl)`.
pub fn v_smith_ggx_correlated(ndv : Float, ndl : Float, alpha : Float) -> Float {
  let a2 = alpha * alpha
  let ggx_v = ndl * (ndv * ndv * (1.0F - a2) + a2).sqrt()
  let ggx_l = ndv * (ndl * ndl * (1.0F - a2) + a2).sqrt()
  0.5F / (ggx_v + ggx_l + 1.0e-5F)
}

///|
/// Charlie sheen normal distribution function (Conty & Kulla 2017).
pub fn d_charlie(ndh : Float, roughness : Float) -> Float {
  let inv_r = 1.0F / (roughness * roughness)
  let cos2h = ndh * ndh
  let sin2h = if 1.0F - cos2h > 0.0F { 1.0F - cos2h } else { 0.0F }
  let pow_t = Float::from_double(
    @math.pow(sin2h.to_double(), (inv_r * 0.5F).to_double()),
  )
  (2.0F + inv_r) * pow_t / (2.0F * 3.1415927F)
}

///|
/// Evaluates the multi-lobe extended PBR model in linear RGB.
pub fn evaluate_extended_pbr(
  mat : ExtendedPbr,
  normal : @moonmath.Vec3,
  view_dir : @moonmath.Vec3,
  light_dir : @moonmath.Vec3,
  light_color : @moonrgba.Color,
) -> @moonrgba.Color {
  if mat.unlit {
    return mat.base.albedo
  }
  let n = normal.normalize_or(@moonmath.Vec3::unit_y())
  let v = view_dir.normalize_or(@moonmath.Vec3::unit_z())
  let l = light_dir.normalize_or(@moonmath.Vec3::unit_y())
  let h = (v + l).normalize_or(n)
  let ndl = clamp01(n.dot(l))
  let ndv = clamp01(n.dot(v))
  let ndh = clamp01(n.dot(h))
  let hdv = clamp01(h.dot(v))

  let albedo = color_to_vec3(mat.base.albedo)
  let f0_d = ior_to_f0(mat.ior)
  let f0 = @moonmath.Vec3::splat(f0_d).lerp(albedo, mat.base.metallic)
  let fresnel_f = Float::from_double(@math.pow((1.0F - hdv).to_double(), 5.0))
  let fresnel = f0 + (@moonmath.Vec3::splat(1.0F) - f0).scale(fresnel_f)

  let a = mat.base.roughness * mat.base.roughness
  let a2 = a * a
  let denom = ndh * ndh * (a2 - 1.0F) + 1.0F
  let d = a2 / (3.1415927F * denom * denom + 1.0e-5F)
  let vis = v_smith_ggx_correlated(ndv, ndl, a)
  let spec = fresnel.scale(d * vis)

  let kd = (@moonmath.Vec3::splat(1.0F) - fresnel).scale(
    (1.0F - mat.base.metallic) * (1.0F - mat.transmission),
  )
  let diff = (albedo * kd).scale(1.0F / 3.1415927F)

  // Clearcoat lobe (dielectric F0 = 0.04).
  let cc_a = mat.clearcoat_roughness * mat.clearcoat_roughness
  let cc_a2 = cc_a * cc_a
  let cc_denom = ndh * ndh * (cc_a2 - 1.0F) + 1.0F
  let cc_d = cc_a2 / (3.1415927F * cc_denom * cc_denom + 1.0e-5F)
  let cc_f = 0.04F + 0.96F * fresnel_f
  let cc_vis = v_smith_ggx_correlated(ndv, ndl, cc_a)
  let cc_spec = @moonmath.Vec3::splat(mat.clearcoat * cc_f * cc_d * cc_vis)

  // Sheen lobe (Charlie BRDF).
  let sheen_col = color_to_vec3(mat.sheen_color)
  let sheen = sheen_col.scale(d_charlie(ndh, mat.sheen_roughness) * 0.25F)

  // Simple subsurface wrap diffuse contribution.
  let wrap_ndl = clamp01((n.dot(l) + mat.subsurface) / (1.0F + mat.subsurface))
  let sss = albedo.scale(mat.subsurface * wrap_ndl * 0.25F)

  let l_col = color_to_vec3(light_color)
  let direct = (diff + spec + cc_spec + sheen) * l_col.scale(ndl) + sss * l_col
  let ambient = albedo.scale(0.08F * mat.base.ao)
  let em = color_to_vec3(mat.base.emissive).scale(mat.emissive_strength)
  vec3_to_color(
    ambient + direct + em,
    Float::from_double(mat.base.albedo.alpha),
  )
}

///|
pub impl Material for ExtendedPbr with fn kind_name(_self) {
  "pbr"
}

///|
pub impl Material for ExtendedPbr with fn base_color(self) {
  self.base.albedo
}

///|
pub impl Material for ExtendedPbr with fn evaluate(
  self,
  normal,
  view_dir,
  light_dir,
  light_color,
) {
  evaluate_extended_pbr(self, normal, view_dir, light_dir, light_color)
}

///|
pub impl Material for ExtendedPbr with fn pack_uniforms(self) {
  let a = color_to_vec3(self.base.albedo)
  let e = color_to_vec3(self.base.emissive).scale(self.emissive_strength)
  [
    a.x,
    a.y,
    a.z,
    Float::from_double(self.base.albedo.alpha),
    self.base.metallic,
    self.base.roughness,
    self.base.ao,
    self.clearcoat,
    e.x,
    e.y,
    e.z,
    self.transmission,
    self.ior,
    self.clearcoat_roughness,
    self.anisotropy,
    self.subsurface,
  ]
}
