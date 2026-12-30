// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Conservative hierarchical-Z depth pyramid for software/CPU occlusion culling.
pub struct HiZBuffer {
  width : Int32
  height : Int32
  levels : Array[Array[Float]]
}

///|
/// Builds a max-depth mip pyramid from a linear depth buffer in [0, 1].
pub fn HiZBuffer::build(
  width : Int32,
  height : Int32,
  depths : Array[Float],
) -> HiZBuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let base : Array[Float] = Array(capacity=w * h)
  for i in 0..<(w * h) {
    base.push(if i < depths.length() { depths[i] } else { 1.0F })
  }
  let levels : Array[Array[Float]] = [base]
  let mut cw = w
  let mut ch = h
  while cw > 1 || ch > 1 {
    let nw = if cw > 1 { (cw + 1) / 2 } else { 1 }
    let nh = if ch > 1 { (ch + 1) / 2 } else { 1 }
    let prev = levels[levels.length() - 1]
    let next : Array[Float] = Array(capacity=nw * nh)
    for y in 0..<nh {
      for x in 0..<nw {
        let sx = x * 2
        let sy = y * 2
        let mut mx = prev[sy * cw + sx]
        if sx + 1 < cw {
          let v = prev[sy * cw + sx + 1]
          if v > mx {
            mx = v
          }
        }
        if sy + 1 < ch {
          let v = prev[(sy + 1) * cw + sx]
          if v > mx {
            mx = v
          }
        }
        if sx + 1 < cw && sy + 1 < ch {
          let v = prev[(sy + 1) * cw + sx + 1]
          if v > mx {
            mx = v
          }
        }
        next.push(mx)
      }
    }
    levels.push(next)
    cw = nw
    ch = nh
  }
  { width: w, height: h, levels, }
}

///|
/// Returns true if a screen-space rectangle [u0,u1]×[v0,v1] at minimum depth `min_z`
/// is strictly behind every occluder in the coarsest covering pyramid level.
pub fn HiZBuffer::is_occluded(
  self : HiZBuffer,
  u0 : Float,
  v0 : Float,
  u1 : Float,
  v1 : Float,
  min_z : Float,
) -> Bool {
  let max_lvl = self.levels.length() - 1
  let cu0 = if u0 < 0.0F { 0.0F } else if u0 > 1.0F { 1.0F } else { u0 }
  let cv0 = if v0 < 0.0F { 0.0F } else if v0 > 1.0F { 1.0F } else { v0 }
  let cu1 = if u1 < 0.0F { 0.0F } else if u1 > 1.0F { 1.0F } else { u1 }
  let cv1 = if v1 < 0.0F { 0.0F } else if v1 > 1.0F { 1.0F } else { v1 }
  let span_x = (cu1 - cu0) * Float::from_int(self.width)
  let span_y = (cv1 - cv0) * Float::from_int(self.height)
  let span = if span_x > span_y { span_x } else { span_y }
  let mut lvl = 0
  let mut s = span
  while s > 2.0F && lvl < max_lvl {
    s = s * 0.5F
    lvl = lvl + 1
  }
  let lw = (self.width + (1 << lvl) - 1) >> lvl
  let lh = (self.height + (1 << lvl) - 1) >> lvl
  let x0 = (cu0 * Float::from_int(lw - 1)).to_int()
  let y0 = (cv0 * Float::from_int(lh - 1)).to_int()
  let x1 = (cu1 * Float::from_int(lw - 1)).to_int()
  let y1 = (cv1 * Float::from_int(lh - 1)).to_int()
  let data = self.levels[lvl]
  let mut max_d = 0.0F
  for y in y0..<=y1 {
    for x in x0..<=x1 {
      let d = data[y * lw + x]
      if d > max_d {
        max_d = d
      }
    }
  }
  min_z > max_d
}

///|
/// Distance-driven level-of-detail selector.
#derive(Eq, @debug.Debug)
pub(all) struct LodGroup {
  distances : Array[Float]
}

///|
/// Creates an LOD group from ascending switch distances.
pub fn LodGroup::new(distances : Array[Float]) -> LodGroup {
  { distances, }
}

///|
/// Selects the LOD index for a camera-to-object distance.
pub fn LodGroup::select(self : LodGroup, distance : Float) -> Int32 {
  for i in 0..<self.distances.length() {
    if distance < self.distances[i] {
      return i
    }
  }
  self.distances.length()
}

///|
/// Computes a smooth cross-fade dither factor in `[0, 1]` near LOD switch thresholds.
pub fn LodGroup::dither_factor(
  self : LodGroup,
  distance : Float,
  fade_width~ : Float = 1.0F,
) -> Float {
  let fw = if fade_width > 1.0e-4F { fade_width } else { 1.0e-4F }
  for d in self.distances {
    let delta = (distance - d).abs()
    if delta < fw {
      return delta / fw
    }
  }
  1.0F
}

///|
/// WGSL compute shader for two-phase GPU Hi-Z depth pyramid downsampling and occlusion culling.
pub let hiz_cull_wgsl : String =
  #|struct CullParams {
  #|  instance_count: u32,
  #|  pyramid_width: u32,
  #|  pyramid_height: u32,
  #|  max_mip: u32,
  #|}
  #|
  #|struct AabbItem {
  #|  uv_min_max: vec4<f32>,
  #|  min_depth: f32,
  #|  _pad0: f32,
  #|  _pad1: f32,
  #|  _pad2: f32,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> params: CullParams;
  #|@group(0) @binding(1) var hiz_tex: texture_2d<f32>;
  #|@group(0) @binding(2) var<storage, read> bounds: array<AabbItem>;
  #|@group(0) @binding(3) var<storage, read_write> visible: array<u32>;
  #|
  #|@compute @workgroup_size(64)
  #|fn cs_cull(@builtin(global_invocation_id) gid: vec3<u32>) {
  #|  let idx = gid.x;
  #|  if (idx >= params.instance_count) { return; }
  #|  let b = bounds[idx];
  #|  let span_x = max(b.uv_min_max.z - b.uv_min_max.x, 0.0) * f32(params.pyramid_width);
  #|  let span_y = max(b.uv_min_max.w - b.uv_min_max.y, 0.0) * f32(params.pyramid_height);
  #|  let mip = min(u32(ceil(log2(max(max(span_x, span_y), 1.0)))), params.max_mip);
  #|  let dim = max(vec2<u32>(params.pyramid_width >> mip, params.pyramid_height >> mip), vec2<u32>(1u));
  #|  let p0 = vec2<i32>(clamp(b.uv_min_max.xy, vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(dim - vec2<u32>(1u)));
  #|  let p1 = vec2<i32>(clamp(b.uv_min_max.zw, vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(dim - vec2<u32>(1u)));
  #|  let d0 = textureLoad(hiz_tex, p0, i32(mip)).r;
  #|  let d1 = textureLoad(hiz_tex, vec2<i32>(p1.x, p0.y), i32(mip)).r;
  #|  let d2 = textureLoad(hiz_tex, vec2<i32>(p0.x, p1.y), i32(mip)).r;
  #|  let d3 = textureLoad(hiz_tex, p1, i32(mip)).r;
  #|  let max_d = max(max(d0, d1), max(d2, d3));
  #|  visible[idx] = select(0u, 1u, b.min_depth <= max_d);
  #|}
