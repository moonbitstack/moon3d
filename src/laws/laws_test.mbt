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
  assert_eq(@laws.alias_slot_bound(-1, 4), 0)
  assert_eq(@laws.alias_slot_bound(9, 4), 3)
  assert_eq(@laws.dead_pass_cull_bound(7, 5), 5)
  assert_true(@laws.reversed_z_order(900, 100))
  assert_eq(@laws.cascade_coverage_span(1, 10, 20), 31)
  assert_eq(@laws.lod_level_bound(5, 3), 3)
  assert_eq(@laws.cluster_index_bound(1, 2, 3, 4, 4, 4), 57)
  assert_eq(@laws.safe_exposure_milli(50), 100)
  assert_eq(@laws.splat_tile_bound(2, 3, 8, 8), 26)
}
