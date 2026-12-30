// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// GPU compute shader for 4-influence Linear Blend Skinning (LBS).
pub let lbs_skin_wgsl : String =
  #|struct SkinVertex {
  #|  pos: vec4<f32>,
  #|  normal: vec4<f32>,
  #|  joints: vec4<u32>,
  #|  weights: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<storage, read> src_verts: array<SkinVertex>;
  #|@group(0) @binding(1) var<storage, read> joints_mat: array<mat4x4<f32>>;
  #|@group(0) @binding(2) var<storage, read_write> dst_verts: array<SkinVertex>;
  #|
  #|@compute @workgroup_size(64)
  #|fn cs_lbs(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let i = gid.x;
  #|  if (i >= arrayLength(&src_verts)) { return; }
  #|  let v = src_verts[i];
  #|  let m =
  #|    joints_mat[v.joints.x] * v.weights.x +
  #|    joints_mat[v.joints.y] * v.weights.y +
  #|    joints_mat[v.joints.z] * v.weights.z +
  #|    joints_mat[v.joints.w] * v.weights.w;
  #|  var out = v;
  #|  out.pos = vec4<f32>((m * vec4<f32>(v.pos.xyz, 1.0)).xyz, 1.0);
  #|  out.normal = vec4<f32>(normalize((m * vec4<f32>(v.normal.xyz, 0.0)).xyz), 0.0);
  #|  dst_verts[i] = out;
  #|}

///|
/// GPU compute shader for volume-preserving Dual Quaternion Skinning (DQS)
/// with hemisphere sign alignment to eliminate candy-wrapper collapse.
pub let dqs_skin_wgsl : String =
  #|struct DualQuatGpu {
  #|  real: vec4<f32>,
  #|  dual: vec4<f32>,
  #|}
  #|
  #|struct SkinVertex {
  #|  pos: vec4<f32>,
  #|  normal: vec4<f32>,
  #|  joints: vec4<u32>,
  #|  weights: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<storage, read> src_verts: array<SkinVertex>;
  #|@group(0) @binding(1) var<storage, read> palette: array<DualQuatGpu>;
  #|@group(0) @binding(2) var<storage, read_write> dst_verts: array<SkinVertex>;
  #|
  #|@compute @workgroup_size(64)
  #|fn cs_dqs(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let i = gid.x;
  #|  if (i >= arrayLength(&src_verts)) { return; }
  #|  let v = src_verts[i];
  #|  let q0 = palette[v.joints.x];
  #|  let q1 = palette[v.joints.y];
  #|  let q2 = palette[v.joints.z];
  #|  let q3 = palette[v.joints.w];
  #|  let s1 = select(1.0, -1.0, dot(q0.real, q1.real) < 0.0);
  #|  let s2 = select(1.0, -1.0, dot(q0.real, q2.real) < 0.0);
  #|  let s3 = select(1.0, -1.0, dot(q0.real, q3.real) < 0.0);
  #|  var br = q0.real * v.weights.x + q1.real * (v.weights.y * s1) + q2.real * (v.weights.z * s2) + q3.real * (v.weights.w * s3);
  #|  var bd = q0.dual * v.weights.x + q1.dual * (v.weights.y * s1) + q2.dual * (v.weights.z * s2) + q3.dual * (v.weights.w * s3);
  #|  let inv_len = 1.0 / max(length(br), 1e-6);
  #|  br = br * inv_len;
  #|  bd = bd * inv_len;
  #|  let rv = br.xyz;
  #|  let dv = bd.xyz;
  #|  let t = 2.0 * (dv * br.w - rv * bd.w + cross(rv, dv));
  #|  let p = v.pos.xyz;
  #|  let n = v.normal.xyz;
  #|  let rp = p + 2.0 * cross(rv, cross(rv, p) + p * br.w) + t;
  #|  let rn = normalize(n + 2.0 * cross(rv, cross(rv, n) + n * br.w));
  #|  var out = v;
  #|  out.pos = vec4<f32>(rp, 1.0);
  #|  out.normal = vec4<f32>(rn, 0.0);
  #|  dst_verts[i] = out;
  #|}

///|
/// GPU compute shader for weighted BlendShape morph target accumulation.
pub let morph_wgsl : String =
  #|struct MorphParams {
  #|  vertex_count: u32,
  #|  target_count: u32,
  #|  _p0: u32,
  #|  _p1: u32,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> params: MorphParams;
  #|@group(0) @binding(1) var<storage, read> base_pos: array<vec4<f32>>;
  #|@group(0) @binding(2) var<storage, read> deltas: array<vec4<f32>>;
  #|@group(0) @binding(3) var<storage, read> weights: array<f32>;
  #|@group(0) @binding(4) var<storage, read_write> out_pos: array<vec4<f32>>;
  #|
  #|@compute @workgroup_size(64)
  #|fn cs_morph(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let v = gid.x;
  #|  if (v >= params.vertex_count) { return; }
  #|  var p = base_pos[v].xyz;
  #|  for (var t = 0u; t < params.target_count; t = t + 1u) {
  #|    let w = weights[t];
  #|    if (abs(w) > 1e-6) {
  #|      p = p + deltas[t * params.vertex_count + v].xyz * w;
  #|    }
  #|  }
  #|  out_pos[v] = vec4<f32>(p, 1.0);
  #|}

///|
/// Packs a `DualQuat` bone palette into flat `Float` storage buffer layout (8 floats per joint).
pub fn pack_dqs_palette(palette : Array[DualQuat]) -> Array[Float] {
  let out : Array[Float] = Array(capacity=palette.length() * 8)
  for dq in palette {
    out.push(dq.real.x)
    out.push(dq.real.y)
    out.push(dq.real.z)
    out.push(dq.real.w)
    out.push(dq.dual.x)
    out.push(dq.dual.y)
    out.push(dq.dual.z)
    out.push(dq.dual.w)
  }
  out
}
