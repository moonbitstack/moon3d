// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Directional sun/moon light source.
#derive(@debug.Debug)
pub(all) struct DirectionalLight {
  direction : @moonmath.Vec3
  color : @moonrgba.Color
  intensity : Float
  cast_shadows : Bool
}

///|
/// Creates a directional light with a normalised direction, colour, intensity and shadow flag.
pub fn DirectionalLight::new(
  direction~ : @moonmath.Vec3 = @moonmath.Vec3::new(-0.4F, -1.0F, -0.3F),
  color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 250, 240),
  intensity~ : Float = 2.0F,
  cast_shadows~ : Bool = true,
) -> DirectionalLight {
  let dir = direction.normalize_or(@moonmath.Vec3::new(0.0F, -1.0F, 0.0F))
  { direction: dir, color, intensity, cast_shadows, }
}

///|
/// Omnidirectional point light with inverse-square + range window attenuation.
#derive(@debug.Debug)
pub(all) struct PointLight {
  position : @moonmath.Vec3
  color : @moonrgba.Color
  intensity : Float
  range : Float
}

///|
/// Creates a point light with inverse-square falloff and a finite range window.
pub fn PointLight::new(
  position : @moonmath.Vec3,
  color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 255, 255),
  intensity~ : Float = 4.0F,
  range~ : Float = 16.0F,
) -> PointLight {
  {
    position,
    color,
    intensity,
    range: if range > 0.01F {
      range
    } else {
      0.01F
    },
  }
}

///|
/// Windowed inverse-square attenuation at a world point; zero outside `range`.
pub fn PointLight::attenuation(
  self : PointLight,
  world_pos : @moonmath.Vec3,
) -> Float {
  let d = (self.position - world_pos).length()
  if d >= self.range {
    return 0.0F
  }
  let ratio = d / self.range
  let r2 = ratio * ratio
  let win = 1.0F - r2 * r2
  let window = if win > 0.0F { win * win } else { 0.0F }
  self.intensity * window / (d * d + 1.0F)
}

///|
/// Cone spotlight with smooth inner/outer angular falloff.
#derive(@debug.Debug)
pub(all) struct SpotLight {
  position : @moonmath.Vec3
  direction : @moonmath.Vec3
  color : @moonrgba.Color
  intensity : Float
  range : Float
  inner_cone : Float
  outer_cone : Float
}

///|
/// Creates a spot light from position and direction with a smooth inner/outer cone.
pub fn SpotLight::new(
  position : @moonmath.Vec3,
  direction : @moonmath.Vec3,
  color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 255, 255),
  intensity~ : Float = 6.0F,
  range~ : Float = 20.0F,
  inner_cone~ : Float = 0.25F,
  outer_cone~ : Float = 0.45F,
) -> SpotLight {
  let dir = direction.normalize_or(@moonmath.Vec3::new(0.0F, -1.0F, 0.0F))
  let outer = if outer_cone > inner_cone {
    outer_cone
  } else {
    inner_cone + 0.01F
  }
  {
    position,
    direction: dir,
    color,
    intensity,
    range: if range > 0.01F {
      range
    } else {
      0.01F
    },
    inner_cone,
    outer_cone: outer,
  }
}

///|
/// Attenuation at a world point combining range falloff with the cone window.
pub fn SpotLight::attenuation(
  self : SpotLight,
  world_pos : @moonmath.Vec3,
) -> Float {
  let to_surf = world_pos - self.position
  let d = to_surf.length()
  if d >= self.range || d <= 1.0e-6F {
    return 0.0F
  }
  let dir_to_surf = to_surf.divide(d)
  let cos_theta = self.direction.dot(dir_to_surf)
  let cos_inner = Float::from_double(@math.cos(self.inner_cone.to_double()))
  let cos_outer = Float::from_double(@math.cos(self.outer_cone.to_double()))
  if cos_theta <= cos_outer {
    return 0.0F
  }
  let cone = if cos_theta >= cos_inner {
    1.0F
  } else {
    (cos_theta - cos_outer) / (cos_inner - cos_outer)
  }
  let ratio = d / self.range
  let win = 1.0F - ratio * ratio * ratio * ratio
  let window = if win > 0.0F { win * win } else { 0.0F }
  self.intensity * cone * window / (d * d + 1.0F)
}

///|
/// Uniform hemisphere ambient term.
#derive(@debug.Debug)
pub(all) struct AmbientLight {
  color : @moonrgba.Color
  intensity : Float
}

///|
/// Creates an ambient fill light with a colour and intensity.
pub fn AmbientLight::new(
  color~ : @moonrgba.Color = @moonrgba.Color::rgb(120, 140, 180),
  intensity~ : Float = 0.25F,
) -> AmbientLight {
  { color, intensity, }
}

///|
/// A single cascade split in a Cascaded Shadow Map (CSM).
#derive(Eq, @debug.Debug)
pub(all) struct CascadeSplit {
  near_z : Float
  far_z : Float
  light_view_proj : @moonmath.Mat4
}

///|
/// Practical split scheme (log-uniform blend) for Cascaded Shadow Maps.
pub fn compute_csm_splits(
  near : Float,
  far : Float,
  count~ : Int32 = 4,
  lambda~ : Float = 0.65F,
  light_dir~ : @moonmath.Vec3 = @moonmath.Vec3::new(-0.4F, -1.0F, -0.3F),
  focus_center~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
) -> Array[CascadeSplit] {
  let n = if count < 1 { 1 } else if count > 8 { 8 } else { count }
  let safe_near = if near > 0.01F { near } else { 0.01F }
  let safe_far = if far > safe_near { far } else { safe_near + 10.0F }
  let dir = light_dir.normalize_or(@moonmath.Vec3::new(0.0F, -1.0F, 0.0F))
  let up = if dir.y.abs() > 0.95F {
    @moonmath.Vec3::unit_z()
  } else {
    @moonmath.Vec3::unit_y()
  }
  let splits : Array[CascadeSplit] = []
  let mut prev = safe_near
  for i = 1; i <= n; i = i + 1 {
    let p = Float::from_int(i) / Float::from_int(n)
    let log_split = safe_near *
      Float::from_double(
        @math.pow((safe_far / safe_near).to_double(), p.to_double()),
      )
    let lin_split = safe_near + (safe_far - safe_near) * p
    let cur = lambda * log_split + (1.0F - lambda) * lin_split
    let radius = cur * 0.6F
    let eye = focus_center - dir.scale(radius * 2.0F)
    let lv = @moonmath.Mat4::look_at(eye, focus_center, up)
    let lp = @moonmath.Mat4::orthographic(
      -radius,
      radius,
      -radius,
      radius,
      0.1F,
      radius * 4.0F,
    )
    splits.push({ near_z: prev, far_z: cur, light_view_proj: lp * lv, })
    prev = cur
  }
  splits
}

///|
/// Scene lighting rig bundling ambient, directional, point, and spot lights.
#derive(@debug.Debug)
pub(all) struct LightRig {
  ambient : AmbientLight
  directional : Array[DirectionalLight]
  points : Array[PointLight]
  spots : Array[SpotLight]
}

///|
/// Creates a light rig; the default directional array holds one key light.
pub fn LightRig::new(
  ambient~ : AmbientLight = AmbientLight::new(),
  directional~ : Array[DirectionalLight] = [DirectionalLight::new()],
  points~ : Array[PointLight] = [],
  spots~ : Array[SpotLight] = [],
) -> LightRig {
  { ambient, directional, points, spots, }
}
