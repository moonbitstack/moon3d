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
