// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "moon3d law invariants" {
  assert_eq(@laws.clamp_toon_bands(1), 2)
  assert_eq(@laws.clamp_toon_bands(20), 16)
  assert_eq(@laws.next_cascade_far(10, 40), 50)
  assert_eq(@laws.cull_count_bound(12, 8), 8)
  assert_eq(@laws.safe_viewport_dim(0), 1)
  assert_eq(@laws.safe_viewport_dim(99999), 16384)
}
