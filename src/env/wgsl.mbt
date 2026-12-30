// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Hillaire atmospheric transmittance LUT WGSL compute shader.
pub let sky_transmittance_wgsl : String =
  #|struct AtmosParams {
  #|  rayleigh_coeff: vec4<f32>,
  #|  mie_coeff_g: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: AtmosParams;
  #|@group(0) @binding(1) var lut_out: texture_storage_2d<rgba16float, write>;
  #|
  #|@compute @workgroup_size(8, 8)
  #|fn cs_transmittance(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let dims = textureDimensions(lut_out);
  #|  if (gid.x >= dims.x || gid.y >= dims.y) { return; }
  #|  let u = (f32(gid.x) + 0.5) / f32(dims.x);
  #|  let cz = max(u, 0.02);
  #|  let optical_depth = 1.0 / (cz + 0.08);
  #|  let ext = (p.rayleigh_coeff.xyz + vec3<f32>(p.mie_coeff_g.x)) * optical_depth;
  #|  let t = exp(-ext);
  #|  textureStore(lut_out, vec2<i32>(gid.xy), vec4<f32>(t, 1.0));
  #|}

///|
/// Hillaire Rayleigh + Henyey-Greenstein Mie physical sky WGSL fragment shader.
pub let sky_atmos_wgsl : String =
  #|struct SkyParams {
  #|  sun_dir_intensity: vec4<f32>,
  #|  rayleigh_coeff: vec4<f32>,
  #|  mie_coeff_g: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: SkyParams;
  #|
  #|fn rayleigh_phase(mu: f32) -> f32 {
  #|  return 0.059683104 * (1.0 + mu * mu);
  #|}
  #|
  #|fn mie_phase(mu: f32, g: f32) -> f32 {
  #|  let g2 = g * g;
  #|  let d = max(1.0 + g2 - 2.0 * g * mu, 1e-4);
  #|  return 0.07957747 * (1.0 - g2) / pow(d, 1.5);
  #|}
  #|
  #|@fragment
  #|fn fs_sky(@location(0) view_dir: vec3<f32>) -> @location(0) vec4<f32> {
  #|  let d = normalize(view_dir);
  #|  let sun = normalize(p.sun_dir_intensity.xyz);
  #|  let up_cos = max(d.y, 0.0);
  #|  let mu = dot(d, sun);
  #|  let air_mass = 1.0 / (up_cos + 0.15);
  #|  let sun_opt = 1.0 / (max(sun.y, 0.02) + 0.08);
  #|  let sun_t = exp(-(p.rayleigh_coeff.xyz + vec3<f32>(p.mie_coeff_g.x)) * sun_opt);
  #|  let r_scat = p.rayleigh_coeff.xyz * (rayleigh_phase(mu) * air_mass);
  #|  let m_scat = vec3<f32>(p.mie_coeff_g.x * mie_phase(mu, p.mie_coeff_g.y) * air_mass);
  #|  let twilight = clamp((sun.y + 0.15) / 0.30, 0.05, 1.0);
  #|  let col = max((r_scat + m_scat) * (sun_t * (p.sun_dir_intensity.w * twilight)), vec3<f32>(0.0));
  #|  return vec4<f32>(col, 1.0);
  #|}

///|
/// 3D Froxel exponential height volumetric fog integration WGSL compute shader.
pub let froxel_fog_wgsl : String =
  #|struct FogParams {
  #|  grid: vec4<u32>,
  #|  near_far_density_falloff: vec4<f32>,
  #|  inscatter_color: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: FogParams;
  #|@group(0) @binding(1) var froxel_out: texture_storage_3d<rgba16float, write>;
  #|
  #|@compute @workgroup_size(4, 4, 4)
  #|fn cs_froxel(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  if (gid.x >= p.grid.x || gid.y >= p.grid.y || gid.z >= p.grid.z) { return; }
  #|  let near = p.near_far_density_falloff.x;
  #|  let far = p.near_far_density_falloff.y;
  #|  let density = p.near_far_density_falloff.z;
  #|  let falloff = p.near_far_density_falloff.w;
  #|  let frac = f32(gid.z) / max(f32(p.grid.z), 1.0);
  #|  let depth = near * pow(far / max(near, 1e-4), frac);
  #|  let height_norm = f32(gid.y) / max(f32(p.grid.y), 1.0);
  #|  let h_factor = exp(-falloff * height_norm * 10.0);
  #|  let trans = exp(-density * depth * h_factor);
  #|  let scat = p.inscatter_color.rgb * (1.0 - trans);
  #|  textureStore(froxel_out, vec3<i32>(gid), vec4<f32>(scat, trans));
  #|}
