// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// McGuire-Bavoil WBOIT accumulation fragment shader (writes accum RGBA + revealage R).
pub let wboit_accum_wgsl : String =
  #|struct WboitOut {
  #|  @location(0) accum: vec4<f32>,
  #|  @location(1) revealage: f32,
  #|}
  #|
  #|fn wboit_weight(z: f32, alpha: f32) -> f32 {
  #|  let az = abs(z);
  #|  let denom = 1e-5 + pow(az / 5.0, 2.0) + pow(az / 200.0, 6.0);
  #|  return clamp(alpha * (10.0 / denom), 1e-2, 3000.0);
  #|}
  #|
  #|@fragment
  #|fn fs_accum(@location(0) color: vec4<f32>, @location(1) view_z: f32) -> WboitOut {
  #|  var out: WboitOut;
  #|  let a = clamp(color.a, 0.0, 1.0);
  #|  let w = wboit_weight(view_z, a);
  #|  out.accum = vec4<f32>(color.rgb * a * w, a * w);
  #|  out.revealage = a;
  #|  return out;
  #|}

///|
/// McGuire-Bavoil WBOIT resolve/composite fragment shader over opaque background.
pub let wboit_composite_wgsl : String =
  #|@group(0) @binding(0) var accum_tex: texture_2d<f32>;
  #|@group(0) @binding(1) var reveal_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var smp: sampler;
  #|
  #|@fragment
  #|fn fs_composite(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  #|  let accum = textureSample(accum_tex, smp, uv);
  #|  let reveal = textureSample(reveal_tex, smp, uv).r;
  #|  let avg = accum.rgb / max(accum.a, 1e-5);
  #|  return vec4<f32>(avg, 1.0 - reveal);
  #|}

///|
/// Forward bounding-box projected decal WGSL fragment shader.
pub let decal_project_wgsl : String =
  #|struct DecalParams {
  #|  inv_model: mat4x4<f32>,
  #|  color: vec4<f32>,
  #|  softness: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> d: DecalParams;
  #|@group(0) @binding(1) var decal_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var decal_smp: sampler;
  #|
  #|@fragment
  #|fn fs_decal(@location(0) world_pos: vec3<f32>) -> @location(0) vec4<f32> {
  #|  let local = (d.inv_model * vec4<f32>(world_pos, 1.0)).xyz;
  #|  if (abs(local.x) > 0.5 || abs(local.y) > 0.5 || abs(local.z) > 0.5) { discard; }
  #|  let uv = vec2<f32>(local.x + 0.5, local.z + 0.5);
  #|  let fade = clamp((0.5 - abs(local.y)) / max(d.softness.x, 1e-4), 0.0, 1.0);
  #|  let tex = textureSample(decal_tex, decal_smp, uv) * d.color;
  #|  return vec4<f32>(tex.rgb, tex.a * fade * d.softness.y);
  #|}

///|
/// Unlit depth-overlay WGSL shader for interactive 3D transform gizmo handles.
pub let gizmo_overlay_wgsl : String =
  #|struct GizmoUniforms {
  #|  mvp: mat4x4<f32>,
  #|  color: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: GizmoUniforms;
  #|
  #|@vertex
  #|fn vs_main(@location(0) pos: vec3<f32>) -> @builtin(position) vec4<f32> {
  #|  return u.mvp * vec4<f32>(pos, 1.0);
  #|}
  #|
  #|@fragment
  #|fn fs_main() -> @location(0) vec4<f32> {
  #|  return u.color;
  #|}
