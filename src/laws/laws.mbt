// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Clamps a Toon band count into the proved range 2..16.
pub fn clamp_toon_bands(
  bands : Int32,
) -> Int32 where {
  proof_ensure: result => result >= 2 && result <= 16,
} {
  if bands < 2 {
    2
  } else if bands > 16 {
    16
  } else {
    bands
  }
}

///|
/// Returns the next cascade far plane, proved strictly greater than `prev_far`.
pub fn next_cascade_far(
  prev_far : Int32,
  span : Int32,
) -> Int32 where {
  proof_require: prev_far >= 1 &&
  prev_far <= 100000 &&
  span >= 1 &&
  span <= 100000,
  proof_ensure: result => result > prev_far && result <= 200000,
} {
  prev_far + span
}

///|
/// Clamps a visible node count into the proved range 0..total.
pub fn cull_count_bound(
  visible : Int32,
  total : Int32,
) -> Int32 where {
  proof_require: visible >= 0 && total >= 0,
  proof_ensure: result => result >= 0 && result <= total,
} {
  if visible > total {
    total
  } else {
    visible
  }
}

///|
/// Clamps a viewport dimension into the proved range 1..16384.
pub fn safe_viewport_dim(
  dim : Int32,
) -> Int32 where {
  proof_ensure: result => result >= 1 && result <= 16384,
} {
  if dim < 1 {
    1
  } else if dim > 16384 {
    16384
  } else {
    dim
  }
}

///|
/// Proves a physical transient alias slot index stays strictly below `slot_count`.
pub fn alias_slot_bound(
  slot : Int32,
  slot_count : Int32,
) -> Int32 where {
  proof_require: slot_count >= 1 && slot_count <= 4096,
  proof_ensure: result => result >= 0 && result < slot_count,
} {
  if slot < 0 {
    0
  } else if slot >= slot_count {
    slot_count - 1
  } else {
    slot
  }
}

///|
/// Proves dead-pass culling never increases the executed pass count.
pub fn dead_pass_cull_bound(
  live_passes : Int32,
  total_passes : Int32,
) -> Int32 where {
  proof_require: live_passes >= 0 && total_passes >= 0,
  proof_ensure: result => result >= 0 && result <= total_passes,
} {
  if live_passes > total_passes {
    total_passes
  } else {
    live_passes
  }
}

///|
/// Proves reversed-Z depth ordering maps near plane strictly higher than far plane.
pub fn reversed_z_order(
  near_depth : Int32,
  far_depth : Int32,
) -> Bool where {
  proof_require: near_depth >= 0 &&
  near_depth <= 1000 &&
  far_depth >= 0 &&
  far_depth <= 1000 &&
  near_depth > far_depth,
  proof_ensure: result => result,
} {
  near_depth > far_depth
}

///|
/// Proves two contiguous cascade spans cover `[near, near + span_a + span_b]` seamlessly.
pub fn cascade_coverage_span(
  near : Int32,
  span_a : Int32,
  span_b : Int32,
) -> Int32 where {
  proof_require: near >= 0 &&
  near <= 10000 &&
  span_a >= 1 &&
  span_a <= 50000 &&
  span_b >= 1 &&
  span_b <= 50000,
  proof_ensure: result => result == near + span_a + span_b && result > near,
} {
  let mid = near + span_a
  mid + span_b
}

///|
/// Proves a selected LOD level index stays within `0..max_lod`.
pub fn lod_level_bound(
  level : Int32,
  max_lod : Int32,
) -> Int32 where {
  proof_require: max_lod >= 0 && max_lod <= 16,
  proof_ensure: result => result >= 0 && result <= max_lod,
} {
  if level < 0 {
    0
  } else if level > max_lod {
    max_lod
  } else {
    level
  }
}

///|
fn cluster_slice_bound(
  cy : Int32,
  cz : Int32,
  ny : Int32,
  nz : Int32,
) -> Int32 where {
  proof_require: ny >= 1 &&
  ny <= 32 &&
  nz >= 1 &&
  nz <= 32 &&
  cy >= 0 &&
  cy < ny &&
  cz >= 0 &&
  cz < nz,
  proof_ensure: result => result >= 0 && result < ny * nz,
} {
  cz * ny + cy
}

///|
fn cluster_linear_bound(
  cx : Int32,
  slice : Int32,
  nx : Int32,
  slice_count : Int32,
) -> Int32 where {
  proof_require: nx >= 1 &&
  nx <= 32 &&
  slice_count >= 1 &&
  slice_count <= 1024 &&
  cx >= 0 &&
  cx < nx &&
  slice >= 0 &&
  slice < slice_count,
  proof_ensure: result => result >= 0 && result < slice_count * nx,
} {
  slice * nx + cx
}

///|
/// Proves a flattened 3D cluster index stays strictly inside `[0, nx * ny * nz)`.
pub fn cluster_index_bound(
  cx : Int32,
  cy : Int32,
  cz : Int32,
  nx : Int32,
  ny : Int32,
  nz : Int32,
) -> Int32 where {
  proof_require: nx >= 1 &&
  nx <= 32 &&
  ny >= 1 &&
  ny <= 32 &&
  nz >= 1 &&
  nz <= 32 &&
  cx >= 0 &&
  cx < nx &&
  cy >= 0 &&
  cy < ny &&
  cz >= 0 &&
  cz < nz,
  proof_ensure: result => result >= 0 && result < nx * ny * nz,
} {
  let slice = cluster_slice_bound(cy, cz, ny, nz)
  let slice_count = ny * nz
  cluster_linear_bound(cx, slice, nx, slice_count)
}

///|
/// Proves a tone-mapping exposure factor (scaled by 1000) stays positive and bounded.
pub fn safe_exposure_milli(
  ev_milli : Int32,
) -> Int32 where {
  proof_ensure: result => result >= 100 && result <= 16000,
} {
  if ev_milli < 100 {
    100
  } else if ev_milli > 16000 {
    16000
  } else {
    ev_milli
  }
}

///|
/// Proves a 3DGS tile index stays within `[0, tiles_x * tiles_y)`.
pub fn splat_tile_bound(
  tx : Int32,
  ty : Int32,
  tiles_x : Int32,
  tiles_y : Int32,
) -> Int32 where {
  proof_require: tiles_x >= 1 &&
  tiles_x <= 256 &&
  tiles_y >= 1 &&
  tiles_y <= 256 &&
  tx >= 0 &&
  tx < tiles_x &&
  ty >= 0 &&
  ty < tiles_y,
  proof_ensure: result => result >= 0 && result < tiles_x * tiles_y,
} {
  ty * tiles_x + tx
}
