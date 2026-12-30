// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Configuration for shadow map filtering and cascade resolution.
#derive(Eq, @debug.Debug)
pub(all) struct ShadowConfig {
  resolution : Int32
  cascades : Int32
  bias : Float
  normal_bias : Float
  light_size : Float
}

///|
/// Creates a default texel-stabilised 4-cascade shadow configuration.
pub fn ShadowConfig::new(
  resolution~ : Int32 = 2048,
  cascades~ : Int32 = 4,
  bias~ : Float = 0.0015F,
  normal_bias~ : Float = 0.02F,
  light_size~ : Float = 1.5F,
) -> ShadowConfig {
  let res = if resolution < 64 {
    64
  } else if resolution > 8192 {
    8192
  } else {
    resolution
  }
  let cas = if cascades < 1 { 1 } else if cascades > 8 { 8 } else { cascades }
  { resolution: res, cascades: cas, bias, normal_bias, light_size, }
}

///|
/// Estimates Fernando PCSS penumbra radius from receiver and average blocker depth.
pub fn pcss_penumbra(
  receiver_depth : Float,
  blocker_depth : Float,
  light_size : Float,
) -> Float {
  if blocker_depth <= 1.0e-5F || receiver_depth <= blocker_depth {
    return 0.0F
  }
  (receiver_depth - blocker_depth) * light_size / blocker_depth
}

///|
/// 3D view-frustum light cluster grid for Clustered Forward+ shading.
#derive(Eq, @debug.Debug)
pub(all) struct ClusterGrid {
  nx : Int32
  ny : Int32
  nz : Int32
  buckets : Array[Array[Int32]]
}

///|
/// Creates an empty `nx × ny × nz` cluster grid.
pub fn ClusterGrid::new(
  nx~ : Int32 = 16,
  ny~ : Int32 = 9,
  nz~ : Int32 = 24,
) -> ClusterGrid {
  let sx = if nx < 1 { 1 } else { nx }
  let sy = if ny < 1 { 1 } else { ny }
  let sz = if nz < 1 { 1 } else { nz }
  let total = sx * sy * sz
  let buckets : Array[Array[Int32]] = Array(capacity=total)
  for _ in 0..<total {
    buckets.push([])
  }
  { nx: sx, ny: sy, nz: sz, buckets, }
}

///|
/// Total number of clusters in the grid.
pub fn ClusterGrid::count(self : ClusterGrid) -> Int32 {
  self.nx * self.ny * self.nz
}

///|
/// Flat bucket index for `(cx, cy, cz)`, clamped inside grid bounds.
pub fn ClusterGrid::index_of(
  self : ClusterGrid,
  cx : Int32,
  cy : Int32,
  cz : Int32,
) -> Int32 {
  let x = if cx < 0 { 0 } else if cx >= self.nx { self.nx - 1 } else { cx }
  let y = if cy < 0 { 0 } else if cy >= self.ny { self.ny - 1 } else { cy }
  let z = if cz < 0 { 0 } else if cz >= self.nz { self.nz - 1 } else { cz }
  (z * self.ny + y) * self.nx + x
}

///|
/// Clears every cluster bucket before binning a new frame.
pub fn ClusterGrid::clear(self : ClusterGrid) -> Unit {
  for b in self.buckets {
    b.clear()
  }
}

///|
/// Bins a light index into every cluster overlapped by `[x0..x1] × [y0..y1] × [z0..z1]`.
pub fn ClusterGrid::insert_range(
  self : ClusterGrid,
  light_index : Int32,
  x0 : Int32,
  x1 : Int32,
  y0 : Int32,
  y1 : Int32,
  z0 : Int32,
  z1 : Int32,
) -> Unit {
  let min_x = if x0 < 0 { 0 } else { x0 }
  let max_x = if x1 >= self.nx { self.nx - 1 } else { x1 }
  let min_y = if y0 < 0 { 0 } else { y0 }
  let max_y = if y1 >= self.ny { self.ny - 1 } else { y1 }
  let min_z = if z0 < 0 { 0 } else { z0 }
  let max_z = if z1 >= self.nz { self.nz - 1 } else { z1 }
  for z in min_z..<=max_z {
    for y in min_y..<=max_y {
      for x in min_x..<=max_x {
        self.buckets[(z * self.ny + y) * self.nx + x].push(light_index)
      }
    }
  }
}
