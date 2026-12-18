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
