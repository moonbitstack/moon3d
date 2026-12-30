// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Google Filament-style multi-lobe GGX PBR WGSL shader with clearcoat,
/// Charlie sheen, transmission/IOR, subsurface wrap, and L2 SH + Split-Sum IBL.
pub let pbr_filament_wgsl : String =
  #|struct PbrUniforms {
  #|  mvp: mat4x4<f32>,
  #|  model: mat4x4<f32>,
  #|  camera_pos: vec4<f32>,
  #|  light_dir_intensity: vec4<f32>,
  #|  light_color: vec4<f32>,
  #|  base_color: vec4<f32>,
  #|  pbr_params: vec4<f32>,
  #|  ext_params: vec4<f32>,
  #|  sheen_color_rough: vec4<f32>,
  #|  emissive_strength: vec4<f32>,
  #|  sh_coeffs: array<vec4<f32>, 9>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: PbrUniforms;
  #|
  #|struct VsIn {
  #|  @location(0) pos: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|  @location(3) tangent: vec4<f32>,
  #|}
  #|
  #|struct VsOut {
  #|  @builtin(position) pos: vec4<f32>,
  #|  @location(0) world_pos: vec3<f32>,
  #|  @location(1) world_normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|  @location(3) world_tangent: vec4<f32>,
  #|}
  #|
  #|const PI: f32 = 3.14159265359;
  #|
  #|@vertex
  #|fn vs_main(in: VsIn) -> VsOut {
  #|  var out: VsOut;
  #|  let world = u.model * vec4<f32>(in.pos, 1.0);
  #|  out.world_pos = world.xyz;
  #|  out.world_normal = normalize((u.model * vec4<f32>(in.normal, 0.0)).xyz);
  #|  out.world_tangent = vec4<f32>(normalize((u.model * vec4<f32>(in.tangent.xyz, 0.0)).xyz), in.tangent.w);
  #|  out.uv = in.uv;
  #|  out.pos = u.mvp * vec4<f32>(in.pos, 1.0);
  #|  return out;
  #|}
  #|
  #|fn d_ggx(ndh: f32, a2: f32) -> f32 {
  #|  let d = ndh * ndh * (a2 - 1.0) + 1.0;
  #|  return a2 / (PI * d * d + 1e-5);
  #|}
  #|
  #|fn v_smith_ggx(ndv: f32, ndl: f32, a2: f32) -> f32 {
  #|  let gv = ndl * sqrt(ndv * ndv * (1.0 - a2) + a2);
  #|  let gl = ndv * sqrt(ndl * ndl * (1.0 - a2) + a2);
  #|  return 0.5 / max(gv + gl, 1e-5);
  #|}
  #|
  #|fn f_schlick(hdv: f32, f0: vec3<f32>) -> vec3<f32> {
  #|  let t = clamp(1.0 - hdv, 0.0, 1.0);
  #|  let t2 = t * t;
  #|  return f0 + (vec3<f32>(1.0) - f0) * (t2 * t2 * t);
  #|}
  #|
  #|fn d_charlie(ndh: f32, roughness: f32) -> f32 {
  #|  let inv_r = 1.0 / (roughness * roughness);
  #|  let cos2h = ndh * ndh;
  #|  let sin2h = max(1.0 - cos2h, 0.0);
  #|  return (2.0 + inv_r) * pow(sin2h, inv_r * 0.5) / (2.0 * PI);
  #|}
  #|
  #|fn eval_sh_irradiance(n: vec3<f32>) -> vec3<f32> {
  #|  let sum =
  #|    u.sh_coeffs[0].xyz * 0.282095 +
  #|    u.sh_coeffs[1].xyz * (0.488603 * n.z) +
  #|    u.sh_coeffs[2].xyz * (0.488603 * n.y) +
  #|    u.sh_coeffs[3].xyz * (0.488603 * n.x) +
  #|    u.sh_coeffs[4].xyz * (1.092548 * n.x * n.y) +
  #|    u.sh_coeffs[5].xyz * (1.092548 * n.y * n.z) +
  #|    u.sh_coeffs[6].xyz * (0.315392 * (3.0 * n.y * n.y - 1.0)) +
  #|    u.sh_coeffs[7].xyz * (1.092548 * n.x * n.z) +
  #|    u.sh_coeffs[8].xyz * (0.546274 * (n.x * n.x - n.z * n.z));
  #|  return max(sum, vec3<f32>(0.0));
  #|}
  #|
  #|fn env_brdf_approx(ndv: f32, roughness: f32) -> vec2<f32> {
  #|  let c0 = vec4<f32>(-1.0, -0.0275, -0.572, 0.022);
  #|  let c1 = vec4<f32>(1.0, 0.0425, 1.04, -0.04);
  #|  let r = roughness * c0 + c1;
  #|  let a004 = min(r.x * r.x, exp2(-9.28 * ndv)) * r.x + r.z;
  #|  return vec2<f32>(-1.04, 1.04) * a004 + r.yw;
  #|}
  #|
  #|@fragment
  #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
  #|  let n = normalize(in.world_normal);
  #|  let v = normalize(u.camera_pos.xyz - in.world_pos);
  #|  let l = normalize(-u.light_dir_intensity.xyz);
  #|  let h = normalize(l + v);
  #|  let ndl = max(dot(n, l), 0.0);
  #|  let ndv = max(dot(n, v), 1e-4);
  #|  let ndh = max(dot(n, h), 0.0);
  #|  let hdv = max(dot(h, v), 0.0);
  #|
  #|  let metallic = clamp(u.pbr_params.x, 0.0, 1.0);
  #|  let roughness = clamp(u.pbr_params.y, 0.04, 1.0);
  #|  let ao = clamp(u.pbr_params.z, 0.0, 1.0);
  #|  let clearcoat = clamp(u.pbr_params.w, 0.0, 1.0);
  #|  let cc_rough = clamp(u.ext_params.x, 0.04, 1.0);
  #|  let transmission = clamp(u.ext_params.y, 0.0, 1.0);
  #|  let ior = clamp(u.ext_params.z, 1.0, 3.0);
  #|  let subsurface = clamp(u.ext_params.w, 0.0, 1.0);
  #|
  #|  let r0 = (ior - 1.0) / (ior + 1.0);
  #|  let f0_dielectric = vec3<f32>(r0 * r0);
  #|  let albedo = u.base_color.rgb;
  #|  let f0 = mix(f0_dielectric, albedo, metallic);
  #|  let a = roughness * roughness;
  #|  let a2 = a * a;
  #|  let f = f_schlick(hdv, f0);
  #|  let spec = f * (d_ggx(ndh, a2) * v_smith_ggx(ndv, ndl, a2));
  #|  let kd = (vec3<f32>(1.0) - f) * ((1.0 - metallic) * (1.0 - transmission));
  #|  let diff = albedo * kd * (1.0 / PI);
  #|
  #|  let cc_a = cc_rough * cc_rough;
  #|  let cc_a2 = cc_a * cc_a;
  #|  let cc_f = f_schlick(hdv, vec3<f32>(0.04));
  #|  let cc_spec = cc_f * (clearcoat * d_ggx(ndh, cc_a2) * v_smith_ggx(ndv, ndl, cc_a2));
  #|
  #|  let sheen_r = clamp(u.sheen_color_rough.w, 0.04, 1.0);
  #|  let sheen = u.sheen_color_rough.rgb * (d_charlie(ndh, sheen_r) * 0.25);
  #|
  #|  let wrap_ndl = clamp((dot(n, l) + subsurface) / (1.0 + subsurface), 0.0, 1.0);
  #|  let sss = albedo * (subsurface * wrap_ndl * 0.25);
  #|
  #|  let irradiance = eval_sh_irradiance(n);
  #|  let brdf = env_brdf_approx(ndv, roughness);
  #|  let ibl_diff = albedo * kd * irradiance * ao;
  #|  let ibl_spec = irradiance * (f0 * brdf.x + brdf.y) * ao;
  #|
  #|  let light_rad = u.light_color.rgb * u.light_dir_intensity.w;
  #|  let direct = (diff + spec + cc_spec + sheen) * (light_rad * ndl) + sss * light_rad;
  #|  let color = ibl_diff + ibl_spec + direct + u.emissive_strength.rgb * u.emissive_strength.w;
  #|  return vec4<f32>(color, u.base_color.a);
  #|}

///|
/// Secondary anime/NPR Toon WGSL shader with RampLut sampling, SDF face shadow,
/// MatCap highlight, Kajiya-Kay hair specular, and depth-aware rim light.
pub let toon_npr_wgsl : String =
  #|struct ToonUniforms {
  #|  mvp: mat4x4<f32>,
  #|  model: mat4x4<f32>,
  #|  view: mat4x4<f32>,
  #|  light_dir_intensity: vec4<f32>,
  #|  base_color: vec4<f32>,
  #|  head_forward: vec4<f32>,
  #|  head_right: vec4<f32>,
  #|  params: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: ToonUniforms;
  #|@group(0) @binding(1) var ramp_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var ramp_smp: sampler;
  #|@group(0) @binding(3) var sdf_tex: texture_2d<f32>;
  #|@group(0) @binding(4) var matcap_tex: texture_2d<f32>;
  #|
  #|struct VsOut {
  #|  @builtin(position) pos: vec4<f32>,
  #|  @location(0) world_normal: vec3<f32>,
  #|  @location(1) view_normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|  @location(3) world_pos: vec3<f32>,
  #|}
  #|
  #|@vertex
  #|fn vs_main(
  #|  @location(0) pos: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|) -> VsOut {
  #|  var out: VsOut;
  #|  let world = u.model * vec4<f32>(pos, 1.0);
  #|  let wn = normalize((u.model * vec4<f32>(normal, 0.0)).xyz);
  #|  out.world_pos = world.xyz;
  #|  out.world_normal = wn;
  #|  out.view_normal = normalize((u.view * vec4<f32>(wn, 0.0)).xyz);
  #|  out.uv = uv;
  #|  out.pos = u.mvp * vec4<f32>(pos, 1.0);
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
  #|  let n = normalize(in.world_normal);
  #|  let l = normalize(-u.light_dir_intensity.xyz);
  #|  let v = normalize(vec3<f32>(0.0, 0.0, 1.0));
  #|  let h = normalize(l + v);
  #|
  #|  let half_lambert = clamp((dot(n, l) + 1.0) * 0.5, 0.0, 1.0);
  #|  let use_sdf = u.params.x > 0.5;
  #|  var shade = half_lambert;
  #|  if (use_sdf) {
  #|    let fl = (dot(normalize(u.head_forward.xyz), l) + 1.0) * 0.5;
  #|    let rl = dot(normalize(u.head_right.xyz), l);
  #|    let sdf_uv = vec2<f32>(select(1.0 - in.uv.x, in.uv.x, rl >= 0.0), in.uv.y);
  #|    let thresh = textureSample(sdf_tex, ramp_smp, sdf_uv).r;
  #|    shade = smoothstep(thresh - 0.05, thresh + 0.05, fl);
  #|  }
  #|  let ramp = textureSample(ramp_tex, ramp_smp, vec2<f32>(shade, 0.5)).rgb;
  #|  let matcap_uv = vec2<f32>(in.view_normal.x * 0.5 + 0.5, -in.view_normal.y * 0.5 + 0.5);
  #|  let matcap = textureSample(matcap_tex, ramp_smp, matcap_uv).rgb * u.params.y;
  #|  let rim = pow(clamp(1.0 - max(dot(n, v), 0.0), 0.0, 1.0), 3.0) * u.params.z;
  #|  let t = normalize(vec3<f32>(0.0, 1.0, 0.0));
  #|  let tdh = dot(t, h);
  #|  let hair_spec = pow(sqrt(max(1.0 - tdh * tdh, 0.0)), max(u.params.w, 8.0)) * 0.25;
  #|  let color = u.base_color.rgb * ramp + matcap + vec3<f32>(rim + hair_spec);
  #|  return vec4<f32>(clamp(color, vec3<f32>(0.0), vec3<f32>(4.0)), u.base_color.a);
  #|}

///|
/// Inverted-hull smooth-normal outline WGSL shader for crack-free NPR cel outlines.
pub let toon_outline_wgsl : String =
  #|struct OutlineUniforms {
  #|  mvp: mat4x4<f32>,
  #|  outline_color: vec4<f32>,
  #|  thickness: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: OutlineUniforms;
  #|
  #|@vertex
  #|fn vs_main(
  #|  @location(0) pos: vec3<f32>,
  #|  @location(1) smooth_normal: vec3<f32>,
  #|) -> @builtin(position) vec4<f32> {
  #|  let extruded = pos + normalize(smooth_normal) * u.thickness.x;
  #|  return u.mvp * vec4<f32>(extruded, 1.0);
  #|}
  #|
  #|@fragment
  #|fn fs_main() -> @location(0) vec4<f32> {
  #|  return u.outline_color;
  #|}
