// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// 3DGS WGSL compute shader for EWA 2D covariance projection, degree-0 SH colour evaluation,
/// and monotonic depth sort key generation.
pub let splat_project_wgsl : String =
  #|struct SplatParams {
  #|  view: mat4x4<f32>,
  #|  focal: vec2<f32>,
  #|  viewport: vec2<f32>,
  #|  count: u32,
  #|  near: f32,
  #|  _p0: f32,
  #|  _p1: f32,
  #|}
  #|
  #|struct GpuGaussian {
  #|  pos_opacity: vec4<f32>,
  #|  scale: vec4<f32>,
  #|  rot: vec4<f32>,
  #|  sh_dc: vec4<f32>,
  #|}
  #|
  #|struct GpuProjected {
  #|  screen_xy_depth_r: vec4<f32>,
  #|  conic_opacity: vec4<f32>,
  #|  color: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: SplatParams;
  #|@group(0) @binding(1) var<storage, read> gaussians: array<GpuGaussian>;
  #|@group(0) @binding(2) var<storage, read_write> projected: array<GpuProjected>;
  #|@group(0) @binding(3) var<storage, read_write> sort_keys: array<u32>;
  #|
  #|const SH_C0: f32 = 0.28209479;
  #|
  #|@compute @workgroup_size(64)
  #|fn cs_project(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let i = gid.x;
  #|  if (i >= p.count) { return; }
  #|  let g = gaussians[i];
  #|  let pv = (p.view * vec4<f32>(g.pos_opacity.xyz, 1.0)).xyz;
  #|  let z = -pv.z;
  #|  if (z <= p.near) {
  #|    sort_keys[i] = 0xffffffffu;
  #|    projected[i].screen_xy_depth_r = vec4<f32>(-1000.0, -1000.0, z, 0.0);
  #|    return;
  #|  }
  #|  let inv_z = 1.0 / z;
  #|  let sx = pv.x * inv_z * p.focal.x + p.viewport.x * 0.5;
  #|  let sy = -pv.y * inv_z * p.focal.y + p.viewport.y * 0.5;
  #|  let q = normalize(g.rot);
  #|  let s = g.scale.xyz;
  #|  let r00 = (1.0 - 2.0 * (q.y * q.y + q.z * q.z)) * s.x;
  #|  let r01 = 2.0 * (q.x * q.y - q.w * q.z) * s.y;
  #|  let r02 = 2.0 * (q.x * q.z + q.w * q.y) * s.z;
  #|  let r10 = 2.0 * (q.x * q.y + q.w * q.z) * s.x;
  #|  let r11 = (1.0 - 2.0 * (q.x * q.x + q.z * q.z)) * s.y;
  #|  let r12 = 2.0 * (q.y * q.z - q.w * q.x) * s.z;
  #|  let cxx = r00 * r00 + r01 * r01 + r02 * r02;
  #|  let cxy = r00 * r10 + r01 * r11 + r02 * r12;
  #|  let cyy = r10 * r10 + r11 * r11 + r12 * r12;
  #|  let jx = p.focal.x * inv_z;
  #|  let jy = p.focal.y * inv_z;
  #|  let c00 = jx * jx * cxx + 0.3;
  #|  let c01 = jx * jy * cxy;
  #|  let c11 = jy * jy * cyy + 0.3;
  #|  let det = max(c00 * c11 - c01 * c01, 1e-6);
  #|  let inv_d = 1.0 / det;
  #|  let mid = 0.5 * (c00 + c11);
  #|  let radius = ceil(3.0 * sqrt(mid + sqrt(abs(mid * mid - det))));
  #|  let col = clamp(vec3<f32>(0.5) + g.sh_dc.rgb * SH_C0, vec3<f32>(0.0), vec3<f32>(1.0));
  #|  projected[i].screen_xy_depth_r = vec4<f32>(sx, sy, z, radius);
  #|  projected[i].conic_opacity = vec4<f32>(c11 * inv_d, -c01 * inv_d, c00 * inv_d, g.pos_opacity.w);
  #|  projected[i].color = vec4<f32>(col, 1.0);
  #|  sort_keys[i] = 0xffffffffu - bitcast<u32>(z);
  #|}

///|
/// 3DGS WGSL 8-bit radix histogram compute pass (one of 4 passes for 32-bit keys).
pub let splat_radix_wgsl : String =
  #|struct RadixParams { count: u32, shift: u32, _p0: u32, _p1: u32 }
  #|@group(0) @binding(0) var<uniform> p: RadixParams;
  #|@group(0) @binding(1) var<storage, read> keys: array<u32>;
  #|@group(0) @binding(2) var<storage, read_write> hist: array<atomic<u32>>;
  #|@compute @workgroup_size(256)
  #|fn cs_histogram(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let i = gid.x;
  #|  if (i >= p.count) { return; }
  #|  let bucket = (keys[i] >> p.shift) & 0xffu;
  #|  atomicAdd(&hist[bucket], 1u);
  #|}

///|
/// 3DGS `16x16` tile front-to-back alpha-blending rasterizer with Reversed-Z mesh depth test.
pub let splat_raster_wgsl : String =
  #|struct GpuProjected {
  #|  screen_xy_depth_r: vec4<f32>,
  #|  conic_opacity: vec4<f32>,
  #|  color: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<storage, read> projected: array<GpuProjected>;
  #|@group(0) @binding(1) var<storage, read> sorted_idx: array<u32>;
  #|@group(0) @binding(2) var depth_tex: texture_depth_2d;
  #|@group(0) @binding(3) var out_tex: texture_storage_2d<rgba16float, write>;
  #|
  #|@compute @workgroup_size(16, 16)
  #|fn cs_raster(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let dims = textureDimensions(out_tex);
  #|  if (gid.x >= dims.x || gid.y >= dims.y) { return; }
  #|  let px = vec2<f32>(f32(gid.x) + 0.5, f32(gid.y) + 0.5);
  #|  let mesh_depth = textureLoad(depth_tex, vec2<i32>(gid.xy), 0);
  #|  var accum = vec3<f32>(0.0);
  #|  var trans = 1.0;
  #|  let n = arrayLength(&sorted_idx);
  #|  for (var k = 0u; k < n; k = k + 1u) {
  #|    if (trans < 0.004) { break; }
  #|    let s = projected[sorted_idx[k]];
  #|    let d = px - s.screen_xy_depth_r.xy;
  #|    if (abs(d.x) > s.screen_xy_depth_r.w || abs(d.y) > s.screen_xy_depth_r.w) { continue; }
  #|    if (s.screen_xy_depth_r.z <= 0.0 || 1.0 / s.screen_xy_depth_r.z < mesh_depth) { continue; }
  #|    let c = s.conic_opacity;
  #|    let power = -0.5 * (c.x * d.x * d.x + c.z * d.y * d.y) - c.y * d.x * d.y;
  #|    if (power > 0.0) { continue; }
  #|    let alpha = min(0.99, c.w * exp(power));
  #|    if (alpha < 1.0 / 255.0) { continue; }
  #|    accum = accum + s.color.rgb * (alpha * trans);
  #|    trans = trans * (1.0 - alpha);
  #|  }
  #|  textureStore(out_tex, vec2<i32>(gid.xy), vec4<f32>(accum, 1.0 - trans));
  #|}
