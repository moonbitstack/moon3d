// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// 13-tap Karis-weighted anti-firefly Dual-Kawase HDR bloom downsample WGSL shader.
pub let bloom_downsample_wgsl : String =
  #|struct BloomParams {
  #|  texel_size: vec2<f32>,
  #|  threshold: f32,
  #|  soft_knee: f32,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: BloomParams;
  #|@group(0) @binding(1) var src_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var src_smp: sampler;
  #|
  #|fn luma(c: vec3<f32>) -> f32 {
  #|  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  #|}
  #|
  #|fn karis_weight(c: vec3<f32>) -> f32 {
  #|  return 1.0 / (1.0 + luma(c));
  #|}
  #|
  #|@fragment
  #|fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  #|  let t = p.texel_size;
  #|  let a = textureSample(src_tex, src_smp, uv + t * vec2<f32>(-2.0, -2.0)).rgb;
  #|  let b = textureSample(src_tex, src_smp, uv + t * vec2<f32>(0.0, -2.0)).rgb;
  #|  let c = textureSample(src_tex, src_smp, uv + t * vec2<f32>(2.0, -2.0)).rgb;
  #|  let d = textureSample(src_tex, src_smp, uv + t * vec2<f32>(-1.0, -1.0)).rgb;
  #|  let e = textureSample(src_tex, src_smp, uv + t * vec2<f32>(1.0, -1.0)).rgb;
  #|  let f = textureSample(src_tex, src_smp, uv + t * vec2<f32>(-2.0, 0.0)).rgb;
  #|  let g = textureSample(src_tex, src_smp, uv).rgb;
  #|  let h = textureSample(src_tex, src_smp, uv + t * vec2<f32>(2.0, 0.0)).rgb;
  #|  let i = textureSample(src_tex, src_smp, uv + t * vec2<f32>(-1.0, 1.0)).rgb;
  #|  let j = textureSample(src_tex, src_smp, uv + t * vec2<f32>(1.0, 1.0)).rgb;
  #|  let k = textureSample(src_tex, src_smp, uv + t * vec2<f32>(-2.0, 2.0)).rgb;
  #|  let l = textureSample(src_tex, src_smp, uv + t * vec2<f32>(0.0, 2.0)).rgb;
  #|  let m = textureSample(src_tex, src_smp, uv + t * vec2<f32>(2.0, 2.0)).rgb;
  #|  let g0 = (d + e + i + j) * 0.25;
  #|  let g1 = (a + b + f + g) * 0.25;
  #|  let g2 = (b + c + g + h) * 0.25;
  #|  let g3 = (f + g + k + l) * 0.25;
  #|  let g4 = (g + h + l + m) * 0.25;
  #|  let w0 = karis_weight(g0) * 0.5;
  #|  let w1 = karis_weight(g1) * 0.125;
  #|  let w2 = karis_weight(g2) * 0.125;
  #|  let w3 = karis_weight(g3) * 0.125;
  #|  let w4 = karis_weight(g4) * 0.125;
  #|  let sum = (g0 * w0 + g1 * w1 + g2 * w2 + g3 * w3 + g4 * w4) / max(w0 + w1 + w2 + w3 + w4, 1e-5);
  #|  return vec4<f32>(sum, 1.0);
  #|}

///|
/// 9-tap tent-filter Dual-Kawase HDR bloom upsample WGSL shader.
pub let bloom_upsample_wgsl : String =
  #|struct UpsampleParams {
  #|  texel_size: vec2<f32>,
  #|  intensity: f32,
  #|  _pad: f32,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: UpsampleParams;
  #|@group(0) @binding(1) var src_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var src_smp: sampler;
  #|
  #|@fragment
  #|fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  #|  let t = p.texel_size;
  #|  let c = textureSample(src_tex, src_smp, uv).rgb * 4.0;
  #|  let e = (
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(-t.x, 0.0)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(t.x, 0.0)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(0.0, -t.y)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(0.0, t.y)).rgb
  #|  ) * 2.0;
  #|  let d =
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(-t.x, -t.y)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(t.x, -t.y)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(-t.x, t.y)).rgb +
  #|    textureSample(src_tex, src_smp, uv + vec2<f32>(t.x, t.y)).rgb;
  #|  return vec4<f32>(((c + e + d) * (1.0 / 16.0)) * p.intensity, 1.0);
  #|}

///|
/// Horizon-based Ground-Truth Ambient Occlusion (GTAO) WGSL shader.
pub let gtao_wgsl : String =
  #|struct GtaoParams {
  #|  texel_size: vec2<f32>,
  #|  radius: f32,
  #|  intensity: f32,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> p: GtaoParams;
  #|@group(0) @binding(1) var depth_tex: texture_depth_2d;
  #|@group(0) @binding(2) var depth_smp: sampler;
  #|
  #|@fragment
  #|fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  #|  let center = textureSample(depth_tex, depth_smp, uv);
  #|  var occ = 0.0;
  #|  let r = p.radius;
  #|  let dirs = array<vec2<f32>, 4>(
  #|    vec2<f32>(1.0, 0.0), vec2<f32>(-1.0, 0.0),
  #|    vec2<f32>(0.0, 1.0), vec2<f32>(0.0, -1.0),
  #|  );
  #|  for (var i = 0; i < 4; i = i + 1) {
  #|    let d = textureSample(depth_tex, depth_smp, uv + dirs[i] * p.texel_size * 4.0);
  #|    let delta = center - d;
  #|    if (delta > 0.0) {
  #|      let falloff = clamp(1.0 - delta / max(r, 1e-4), 0.0, 1.0);
  #|      occ = occ + (1.0 - falloff * 0.5) * 0.5;
  #|    }
  #|  }
  #|  let ao = clamp(1.0 - (occ * 0.25) * p.intensity, 0.0, 1.0);
  #|  return vec4<f32>(ao, ao, ao, 1.0);
  #|}

///|
/// Builds an HDR `Rgba16float`-to-LDR WGSL tone-mapping shader for the given operator.
pub fn tonemap_wgsl(op : ToneMapOperator) -> String {
  let body = match op {
    Reinhard => "return c / (vec3<f32>(1.0) + c);"
    AcesFilmic =>
      "return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));"
    AgX =>
      "let safe = max(c, vec3<f32>(1e-5)); let t = clamp((log2(safe) + 12.47393) / 16.5, vec3<f32>(0.0), vec3<f32>(1.0)); let t2 = t * t; let t4 = t2 * t2; return clamp(15.5 * t4 * t2 - 40.14 * t4 * t + 31.96 * t4 - 6.868 * t2 * t + 0.4298 * t2 + 0.1191 * t - 0.00232, vec3<f32>(0.0), vec3<f32>(1.0));"
    KhronosPbrNeutral =>
      "let start = 0.76; let d = 1.0 - start; let peak = max(c.r, max(c.g, c.b)); if (peak < start) { return clamp(c, vec3<f32>(0.0), vec3<f32>(1.0)); } let target = 1.0 - d * d / (peak + d - start); return clamp(c * (target / max(peak, 1e-5)), vec3<f32>(0.0), vec3<f32>(1.0));"
  }
  "struct TonemapParams { exposure: f32, _p0: f32, _p1: f32, _p2: f32 }\n" +
  "@group(0) @binding(0) var<uniform> p: TonemapParams;\n" +
  "@group(0) @binding(1) var hdr_tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var hdr_smp: sampler;\n" +
  "fn map_hdr(c: vec3<f32>) -> vec3<f32> { " +
  body +
  " }\n" +
  "@fragment\n" +
  "fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let s = textureSample(hdr_tex, hdr_smp, uv);\n" +
  "  return vec4<f32>(map_hdr(s.rgb * p.exposure), s.a);\n" +
  "}\n"
}

///|
/// Fast Approximate Anti-Aliasing (FXAA) WGSL fragment shader.
pub let fxaa_wgsl : String =
  #|struct FxaaParams { texel_size: vec2<f32>, _p0: f32, _p1: f32 }
  #|@group(0) @binding(0) var<uniform> p: FxaaParams;
  #|@group(0) @binding(1) var src_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var src_smp: sampler;
  #|fn luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.299, 0.587, 0.114)); }
  #|@fragment
  #|fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  #|  let t = p.texel_size;
  #|  let c = textureSample(src_tex, src_smp, uv);
  #|  let lm = luma(c.rgb);
  #|  let lnw = luma(textureSample(src_tex, src_smp, uv + vec2<f32>(-t.x, -t.y)).rgb);
  #|  let lne = luma(textureSample(src_tex, src_smp, uv + vec2<f32>(t.x, -t.y)).rgb);
  #|  let lsw = luma(textureSample(src_tex, src_smp, uv + vec2<f32>(-t.x, t.y)).rgb);
  #|  let lse = luma(textureSample(src_tex, src_smp, uv + vec2<f32>(t.x, t.y)).rgb);
  #|  let dir = vec2<f32>(-((lnw + lne) - (lsw + lse)), (lnw + lsw) - (lne + lse));
  #|  let r = textureSample(src_tex, src_smp, uv + dir * t * 0.25).rgb;
  #|  let l = textureSample(src_tex, src_smp, uv - dir * t * 0.25).rgb;
  #|  let avg = (r + l) * 0.5;
  #|  let edge = abs(luma(avg) - lm);
  #|  return vec4<f32>(mix(c.rgb, avg, clamp(edge * 4.0, 0.0, 1.0)), c.a);
  #|}
