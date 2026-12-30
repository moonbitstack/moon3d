// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Screen-space projected 2D ellipse produced from a 3D Gaussian via EWA splatting.
#derive(Eq, @debug.Debug)
pub(all) struct ProjectedSplat {
  index : Int32
  screen_x : Float
  screen_y : Float
  view_depth : Float
  conic_a : Float
  conic_b : Float
  conic_c : Float
  radius_px : Float
  opacity : Float
  color : @moonmath.Vec3
}

///|
/// Computes the upper-triangular 3D covariance matrix `Σ = R S S^T R^T`
/// returning `(cxx, cxy, cxz, cyy, cyz, czz)`.
pub fn covariance_3d(
  scale : @moonmath.Vec3,
  rotation : @moonmath.Quat,
) -> (Float, Float, Float, Float, Float, Float) {
  let q = if rotation.length_squared() > 1.0e-12F {
    rotation.normalize()
  } else {
    @moonmath.Quat::identity()
  }
  let x = q.x
  let y = q.y
  let z = q.z
  let w = q.w
  // Rotation matrix columns scaled by `scale`.
  let r00 = (1.0F - 2.0F * (y * y + z * z)) * scale.x
  let r01 = 2.0F * (x * y - w * z) * scale.y
  let r02 = 2.0F * (x * z + w * y) * scale.z
  let r10 = 2.0F * (x * y + w * z) * scale.x
  let r11 = (1.0F - 2.0F * (x * x + z * z)) * scale.y
  let r12 = 2.0F * (y * z - w * x) * scale.z
  let r20 = 2.0F * (x * z - w * y) * scale.x
  let r21 = 2.0F * (y * z + w * x) * scale.y
  let r22 = (1.0F - 2.0F * (x * x + y * y)) * scale.z
  let cxx = r00 * r00 + r01 * r01 + r02 * r02
  let cxy = r00 * r10 + r01 * r11 + r02 * r12
  let cxz = r00 * r20 + r01 * r21 + r02 * r22
  let cyy = r10 * r10 + r11 * r11 + r12 * r12
  let cyz = r10 * r20 + r11 * r21 + r12 * r22
  let czz = r20 * r20 + r21 * r21 + r22 * r22
  (cxx, cxy, cxz, cyy, cyz, czz)
}

///|
/// Four-pass 8-bit LSB radix sort over unsigned 32-bit depth keys,
/// returning permutation indices ordered ascending by key.
pub fn radix_sort_keys(keys : Array[UInt32]) -> Array[Int32] {
  let n = keys.length()
  if n == 0 {
    return []
  }
  let mut idx = Array::makei(n, fn(i) { i })
  let mut tmp = Array::make(n, 0)
  for pass in 0..<4 {
    let shift = pass * 8
    let counts = Array::make(256, 0)
    for i in 0..<n {
      let bucket = ((keys[idx[i]] >> shift) & 0xFFU).reinterpret_as_int()
      counts[bucket] = counts[bucket] + 1
    }
    let mut sum = 0
    for b in 0..<256 {
      let c = counts[b]
      counts[b] = sum
      sum = sum + c
    }
    for i in 0..<n {
      let id = idx[i]
      let bucket = ((keys[id] >> shift) & 0xFFU).reinterpret_as_int()
      let dst = counts[bucket]
      tmp[dst] = id
      counts[bucket] = dst + 1
    }
    let swap = idx
    idx = tmp
    tmp = swap
  }
  idx
}

///|
/// Converts a non-negative float depth to a monotonic sortable `UInt` key.
pub fn depth_to_sort_key(depth : Float) -> UInt32 {
  let d = if depth < 0.0F { 0.0F } else { depth }
  d.reinterpret_as_uint()
}

///|
/// Projects visible Gaussians into screen space via EWA Jacobian approximation
/// and sorts them back-to-front using 4-pass radix sort.
pub fn project_and_sort(
  cloud : SplatCloud,
  view : @moonmath.Mat4,
  focal_x : Float,
  focal_y : Float,
  viewport_w : Float,
  viewport_h : Float,
  near~ : Float = 0.1F,
) -> Array[ProjectedSplat] {
  let projected : Array[ProjectedSplat] = []
  let keys : Array[UInt32] = []
  let hw = viewport_w * 0.5F
  let hh = viewport_h * 0.5F
  for i in 0..<cloud.gaussians.length() {
    let g = cloud.gaussians[i]
    let p_view = view.transform_point(g.position)
    let z = -p_view.z
    if z > near {
      let inv_z = 1.0F / z
      let sx = p_view.x * inv_z * focal_x + hw
      let sy = -p_view.y * inv_z * focal_y + hh
      let (cxx, cxy, _, cyy, _, _) = covariance_3d(g.scale, g.rotation)
      let jx = focal_x * inv_z
      let jy = focal_y * inv_z
      // Low-pass filter (0.3 px^2) prevents aliasing of sub-pixel Gaussians.
      let cov2d_00 = jx * jx * cxx + 0.3F
      let cov2d_01 = jx * jy * cxy
      let cov2d_11 = jy * jy * cyy + 0.3F
      let det = cov2d_00 * cov2d_11 - cov2d_01 * cov2d_01
      if det > 1.0e-6F {
        let inv_det = 1.0F / det
        let conic_a = cov2d_11 * inv_det
        let conic_b = -cov2d_01 * inv_det
        let conic_c = cov2d_00 * inv_det
        let mid = 0.5F * (cov2d_00 + cov2d_11)
        let disc = (mid * mid - det).abs().sqrt()
        let lambda_max = mid + disc
        let radius_px = (3.0F * lambda_max.sqrt()).ceil()
        if sx + radius_px >= 0.0F &&
          sx - radius_px <= viewport_w &&
          sy + radius_px >= 0.0F &&
          sy - radius_px <= viewport_h {
          projected.push({
            index: i,
            screen_x: sx,
            screen_y: sy,
            view_depth: z,
            conic_a,
            conic_b,
            conic_c,
            radius_px,
            opacity: g.opacity,
            color: g.dc_color(),
          })
          // Invert key for back-to-front order (farthest first).
          keys.push(0xFFFFFFFFU - depth_to_sort_key(z))
        }
      }
    }
  }
  let order = radix_sort_keys(keys)
  Array::makei(order.length(), fn(k) { projected[order[k]] })
}
