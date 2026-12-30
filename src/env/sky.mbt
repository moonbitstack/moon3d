// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Physically inspired Rayleigh + Mie sky atmosphere model (Hillaire-style).
#derive(Eq, @debug.Debug)
pub(all) struct Atmosphere {
  sun_direction : @moonmath.Vec3
  sun_intensity : Float
  rayleigh_coeff : @moonmath.Vec3
  mie_coeff : Float
  mie_g : Float
  zenith_scale : Float
}

///|
/// Creates a default Earth-like clear-sky atmosphere model.
pub fn Atmosphere::new(
  sun_direction~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.2F, 0.7F, -0.5F),
  sun_intensity~ : Float = 18.0F,
) -> Atmosphere {
  let dir = sun_direction.normalize_or(@moonmath.Vec3::unit_y())
  {
    sun_direction: dir,
    sun_intensity: if sun_intensity > 0.0F {
      sun_intensity
    } else {
      0.0F
    },
    // Earth Rayleigh sea-level scattering coefficients (scaled for visual range).
    rayleigh_coeff: @moonmath.Vec3::new(0.058F, 0.135F, 0.331F),
    mie_coeff: 0.021F,
    mie_g: 0.76F,
    zenith_scale: 1.0F,
  }
}

///|
/// Computes atmospheric spectral transmittance along a ray with cosine zenith angle.
pub fn Atmosphere::sun_transmittance(
  self : Atmosphere,
  cos_zenith : Float,
) -> @moonmath.Vec3 {
  let cz = if cos_zenith < 0.02F { 0.02F } else { cos_zenith }
  let optical_depth = 1.0F / (cz + 0.08F)
  let r_opt = optical_depth * self.rayleigh_coeff.x
  let g_opt = optical_depth * self.rayleigh_coeff.y
  let b_opt = optical_depth * self.rayleigh_coeff.z
  let m_opt = optical_depth * self.mie_coeff
  @moonmath.Vec3::new(
    Float::from_double(@math.exp(-(r_opt + m_opt).to_double())),
    Float::from_double(@math.exp(-(g_opt + m_opt).to_double())),
    Float::from_double(@math.exp(-(b_opt + m_opt).to_double())),
  )
}

///|
/// Evaluates Rayleigh phase function for scattering cosine `mu`.
fn rayleigh_phase(mu : Float) -> Float {
  0.059683104F * (1.0F + mu * mu)
}

///|
/// Evaluates Henyey-Greenstein Mie phase function for anisotropy `g`.
fn mie_phase(mu : Float, g : Float) -> Float {
  let g2 = g * g
  let denom = 1.0F + g2 - 2.0F * g * mu
  let safe = if denom < 1.0e-4F { 1.0e-4F } else { denom }
  0.07957747F *
  (1.0F - g2) /
  Float::from_double(@math.pow(safe.to_double(), 1.5))
}

///|
/// Evaluates linear HDR sky radiance for a view direction.
/// Never returns NaN or negative channels even below the horizon.
pub fn Atmosphere::eval_sky(
  self : Atmosphere,
  view_dir : @moonmath.Vec3,
) -> @moonmath.Vec3 {
  let d = view_dir.normalize_or(@moonmath.Vec3::unit_y())
  let up_cos = if d.y < 0.0F { 0.0F } else { d.y }
  let mu = d.dot(self.sun_direction)
  let air_mass = 1.0F / (up_cos + 0.15F)
  let sun_t = self.sun_transmittance(self.sun_direction.y)
  let pr = rayleigh_phase(mu)
  let pm = mie_phase(mu, self.mie_g)
  let r_scat = self.rayleigh_coeff.scale(pr * air_mass * self.zenith_scale)
  let m_scat = @moonmath.Vec3::splat(self.mie_coeff * pm * air_mass)
  // Smooth twilight factor so low/negative sun fades gracefully into dusk.
  let twilight = if self.sun_direction.y < -0.15F {
    0.05F
  } else if self.sun_direction.y > 0.15F {
    1.0F
  } else {
    0.05F + (self.sun_direction.y + 0.15F) / 0.30F * 0.95F
  }
  let raw = (r_scat + m_scat) * sun_t.scale(self.sun_intensity * twilight)
  // Below horizon softly blends toward muted ground bounce.
  let ground_fade = if d.y < 0.0F {
    let t = if -d.y > 1.0F { 1.0F } else { -d.y }
    1.0F - t * 0.75F
  } else {
    1.0F
  }
  @moonmath.Vec3::new(
    if raw.x > 0.0F {
      raw.x * ground_fade
    } else {
      0.0F
    },
    if raw.y > 0.0F {
      raw.y * ground_fade
    } else {
      0.0F
    },
    if raw.z > 0.0F {
      raw.z * ground_fade
    } else {
      0.0F
    },
  )
}

///|
/// Evaluates the sky colour as a clamped `@moonrgba.Color` preview.
pub fn Atmosphere::eval_sky_color(
  self : Atmosphere,
  view_dir : @moonmath.Vec3,
) -> @moonrgba.Color {
  let c = self.eval_sky(view_dir)
  let tonemap = fn(v : Float) -> Int32 {
    let mapped = v / (1.0F + v)
    let iv = (mapped * 255.0F + 0.5F).to_int()
    if iv < 0 {
      0
    } else if iv > 255 {
      255
    } else {
      iv
    }
  }
  @moonrgba.Color::rgb(tonemap(c.x), tonemap(c.y), tonemap(c.z))
}
