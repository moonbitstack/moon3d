// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "HdrBuffer Dual-Kawase downsample/upsample and tonemap" {
  let buf = @post.HdrBuffer::new(4, 4)
  for y in 0..<4 {
    for x in 0..<4 {
      buf.set_pixel(x, y, 2.0F, 2.0F, 2.0F, 1.0F)
    }
  }
  let down = @post.dual_kawase_downsample(buf)
  assert_eq(down.width, 2)
  assert_eq(down.height, 2)
  let (dr, _, _, _) = down.get_pixel(0, 0)
  assert_true((dr - 2.0F).abs() < 1.0e-4F)

  let up = @post.dual_kawase_upsample(down, 4, 4)
  let (ur, _, _, _) = up.get_pixel(1, 1)
  assert_true((ur - 2.0F).abs() < 1.0e-4F)

  let rgba = buf.tonemap_to_rgba8(@post.ToneMapOperator::AgX)
  assert_eq(rgba.length(), 4 * 4 * 4)

  let ao = @post.gtao_horizon_factor(1.0F, [0.5F, 0.5F, 0.5F, 0.5F], 1.0F)
  assert_true(ao < 1.0F && ao >= 0.0F)

  assert_true(@post.bloom_downsample_wgsl.contains("karis_weight"))
  assert_true(@post.bloom_upsample_wgsl.contains("fn fs_main"))
  assert_true(@post.gtao_wgsl.contains("depth_tex"))
  assert_true(@post.fxaa_wgsl.contains("luma"))
  assert_true(@post.tonemap_wgsl(@post.ToneMapOperator::AgX).contains("log2"))
  assert_true(
    @post.tonemap_wgsl(@post.ToneMapOperator::KhronosPbrNeutral).contains(
      "0.76",
    ),
  )
  assert_true(
    @post.tonemap_wgsl(@post.ToneMapOperator::AcesFilmic).contains("2.51"),
  )
  assert_true(
    @post.tonemap_wgsl(@post.ToneMapOperator::Reinhard).contains("map_hdr"),
  )
}
