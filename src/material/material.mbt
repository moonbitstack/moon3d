// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
fn color_to_vec3(c : @moonrgba.Color) -> @moonmath.Vec3 {
  let (r, g, b) = c.rgb8()
  @moonmath.Vec3::new(
    Float::from_double(r.to_double() / 255.0),
    Float::from_double(g.to_double() / 255.0),
    Float::from_double(b.to_double() / 255.0),
  )
}

///|
fn vec3_to_color(v : @moonmath.Vec3, alpha : Float) -> @moonrgba.Color {
  let r = (clamp01(v.x) * 255.0F + 0.5F).to_int()
  let g = (clamp01(v.y) * 255.0F + 0.5F).to_int()
  let b = (clamp01(v.z) * 255.0F + 0.5F).to_int()
  @moonrgba.Color::rgb(r, g, b, alpha=clamp01(alpha).to_double())
}

///|
/// Open surface material contract for PBR, Toon, and third-party shaders.
pub(open) trait Material {
  fn kind_name(Self) -> String
  fn base_color(Self) -> @moonrgba.Color
  fn evaluate(
    Self,
    normal : @moonmath.Vec3,
    view_dir : @moonmath.Vec3,
    light_dir : @moonmath.Vec3,
    light_color : @moonrgba.Color,
  ) -> @moonrgba.Color
  fn pack_uniforms(Self) -> FixedArray[Float]
}

///|
/// Metallic-roughness Physically Based Rendering material.
#derive(@debug.Debug)
pub(all) struct PbrMaterial {
  albedo : @moonrgba.Color
  metallic : Float
  roughness : Float
  emissive : @moonrgba.Color
  ao : Float
}

///|
pub fn PbrMaterial::new(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(220, 220, 225),
  metallic~ : Float = 0.0F,
  roughness~ : Float = 0.5F,
  emissive~ : @moonrgba.Color = @moonrgba.Color::rgb(0, 0, 0),
  ao~ : Float = 1.0F,
) -> PbrMaterial {
  {
    albedo,
    metallic: clamp01(metallic),
    roughness: if roughness < 0.04F {
      0.04F
    } else {
      clamp01(roughness)
    },
    emissive,
    ao: clamp01(ao),
  }
}

///|
pub fn evaluate_pbr(
  mat : PbrMaterial,
  normal : @moonmath.Vec3,
  view_dir : @moonmath.Vec3,
  light_dir : @moonmath.Vec3,
  light_color : @moonrgba.Color,
) -> @moonrgba.Color {
  let n = normal.normalize_or(@moonmath.Vec3::unit_y())
  let v = view_dir.normalize_or(@moonmath.Vec3::unit_z())
  let l = light_dir.normalize_or(@moonmath.Vec3::unit_y())
  let h = (v + l).normalize_or(n)
  let ndl = clamp01(n.dot(l))
  let ndv = clamp01(n.dot(v))
  let ndh = clamp01(n.dot(h))
  let hdv = clamp01(h.dot(v))

  let base = color_to_vec3(mat.albedo)
  let f0_dielectric = @moonmath.Vec3::splat(0.04F)
  let f0 = f0_dielectric.lerp(base, mat.metallic)
  let fresnel_factor = Float::from_double(
    @math.pow((1.0F - hdv).to_double(), 5.0),
  )
  let fresnel = f0 + (@moonmath.Vec3::splat(1.0F) - f0).scale(fresnel_factor)

  let a = mat.roughness * mat.roughness
  let a2 = a * a
  let denom = ndh * ndh * (a2 - 1.0F) + 1.0F
  let d = a2 / (3.1415927F * denom * denom + 1.0e-5F)
  let k = (mat.roughness + 1.0F) * (mat.roughness + 1.0F) / 8.0F
  let g_v = ndv / (ndv * (1.0F - k) + k + 1.0e-5F)
  let g_l = ndl / (ndl * (1.0F - k) + k + 1.0e-5F)
  let g = g_v * g_l

  let spec = fresnel.scale(d * g / (4.0F * ndv * ndl + 0.001F))
  let kd = (@moonmath.Vec3::splat(1.0F) - fresnel).scale(1.0F - mat.metallic)
  let diff = (base * kd).scale(1.0F / 3.1415927F)
  let l_col = color_to_vec3(light_color)
  let direct = (diff + spec) * l_col.scale(ndl)
  let ambient = base.scale(0.08F * mat.ao)
  let em = color_to_vec3(mat.emissive)
  vec3_to_color(ambient + direct + em, Float::from_double(mat.albedo.alpha))
}

///|
pub impl Material for PbrMaterial with fn kind_name(_self) {
  "pbr"
}

///|
pub impl Material for PbrMaterial with fn base_color(self) {
  self.albedo
}

///|
pub impl Material for PbrMaterial with fn evaluate(
  self,
  normal,
  view_dir,
  light_dir,
  light_color,
) {
  evaluate_pbr(self, normal, view_dir, light_dir, light_color)
}

///|
pub impl Material for PbrMaterial with fn pack_uniforms(self) {
  let a = color_to_vec3(self.albedo)
  let e = color_to_vec3(self.emissive)
  [
    a.x,
    a.y,
    a.z,
    Float::from_double(self.albedo.alpha),
    self.metallic,
    self.roughness,
    self.ao,
    0.0F,
    e.x,
    e.y,
    e.z,
    1.0F,
  ]
}

///|
/// Stepped cel-shaded Toon material with rim highlight.
#derive(@debug.Debug)
pub(all) struct ToonMaterial {
  albedo : @moonrgba.Color
  bands : Int32
  rim_color : @moonrgba.Color
  rim_power : Float
  shadow_tint : @moonrgba.Color
}

///|
pub fn ToonMaterial::new(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(90, 175, 245),
  bands~ : Int32 = 3,
  rim_color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 255, 255),
  rim_power~ : Float = 3.0F,
  shadow_tint~ : @moonrgba.Color = @moonrgba.Color::rgb(45, 55, 90),
) -> ToonMaterial {
  {
    albedo,
    bands: if bands < 2 {
      2
    } else {
      bands
    },
    rim_color,
    rim_power: if rim_power < 0.5F {
      0.5F
    } else {
      rim_power
    },
    shadow_tint,
  }
}

///|
pub fn evaluate_toon(
  mat : ToonMaterial,
  normal : @moonmath.Vec3,
  view_dir : @moonmath.Vec3,
  light_dir : @moonmath.Vec3,
  light_color : @moonrgba.Color,
) -> @moonrgba.Color {
  let n = normal.normalize_or(@moonmath.Vec3::unit_y())
  let v = view_dir.normalize_or(@moonmath.Vec3::unit_z())
  let l = light_dir.normalize_or(@moonmath.Vec3::unit_y())
  let ndl = clamp01((n.dot(l) + 1.0F) * 0.5F)
  let steps = Float::from_int(mat.bands - 1)
  let quantized = (ndl * steps + 0.5F).floor() / steps
  let lit = color_to_vec3(mat.albedo) * color_to_vec3(light_color)
  let shad = color_to_vec3(mat.shadow_tint) * color_to_vec3(mat.albedo)
  let base = shad.lerp(lit, quantized)
  let ndv = clamp01(n.dot(v))
  let rim = Float::from_double(
    @math.pow((1.0F - ndv).to_double(), mat.rim_power.to_double()),
  )
  let rim_col = color_to_vec3(mat.rim_color).scale(rim * 0.45F)
  vec3_to_color(base + rim_col, Float::from_double(mat.albedo.alpha))
}

///|
pub impl Material for ToonMaterial with fn kind_name(_self) {
  "toon"
}

///|
pub impl Material for ToonMaterial with fn base_color(self) {
  self.albedo
}

///|
pub impl Material for ToonMaterial with fn evaluate(
  self,
  normal,
  view_dir,
  light_dir,
  light_color,
) {
  evaluate_toon(self, normal, view_dir, light_dir, light_color)
}

///|
pub impl Material for ToonMaterial with fn pack_uniforms(self) {
  let a = color_to_vec3(self.albedo)
  let r = color_to_vec3(self.rim_color)
  let s = color_to_vec3(self.shadow_tint)
  [
    a.x,
    a.y,
    a.z,
    Float::from_double(self.albedo.alpha),
    Float::from_int(self.bands),
    self.rim_power,
    1.0F,
    0.0F,
    r.x,
    r.y,
    r.z,
    s.x,
  ]
}

///|
/// User-defined custom material hook for third-party shaders.
pub struct CustomMaterial {
  name : String
  color : @moonrgba.Color
  uniforms : FixedArray[Float]
  shader_fn : (@moonmath.Vec3, @moonmath.Vec3, @moonmath.Vec3, @moonrgba.Color) -> @moonrgba.Color
}

///|
pub fn CustomMaterial::new(
  name : String,
  color : @moonrgba.Color,
  uniforms : FixedArray[Float],
  shader_fn : (@moonmath.Vec3, @moonmath.Vec3, @moonmath.Vec3, @moonrgba.Color) -> @moonrgba.Color,
) -> CustomMaterial {
  { name, color, uniforms, shader_fn, }
}

///|
pub impl Material for CustomMaterial with fn kind_name(self) {
  self.name
}

///|
pub impl Material for CustomMaterial with fn base_color(self) {
  self.color
}

///|
pub impl Material for CustomMaterial with fn evaluate(
  self,
  normal,
  view_dir,
  light_dir,
  light_color,
) {
  (self.shader_fn)(normal, view_dir, light_dir, light_color)
}

///|
pub impl Material for CustomMaterial with fn pack_uniforms(self) {
  self.uniforms
}

///|
/// Named material registry supporting built-in and Custom materials.
pub struct MaterialRegistry {
  entries : Map[String, &Material]
}

///|
pub fn MaterialRegistry::new() -> MaterialRegistry {
  { entries: Map([]), }
}

///|
pub fn MaterialRegistry::register(
  self : MaterialRegistry,
  name : String,
  material : &Material,
) -> Unit {
  self.entries[name] = material
}

///|
pub fn MaterialRegistry::get(
  self : MaterialRegistry,
  name : String,
) -> &Material? {
  self.entries.get(name)
}

///|
pub fn MaterialRegistry::len(self : MaterialRegistry) -> Int32 {
  self.entries.length()
}
