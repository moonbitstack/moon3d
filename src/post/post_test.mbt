// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "PostStack runs Bloom, ToneMap, and FXAA cleanly" {
  let w = 4
  let h = 4
  let raw = FixedArray::make(w * h * 4, b'\x00')
  for i = 0; i < w * h; i = i + 1 {
    let b = i * 4
    raw[b] = if i == 5 { b'\xff' } else { b'\x20' }
    raw[b + 1] = b'\x30'
    raw[b + 2] = b'\x40'
    raw[b + 3] = b'\xff'
  }
  let stack = @post.PostStack::new()
  stack.push(@post.BloomPass::new(threshold=0.5F, intensity=0.5F))
  stack.push(
    @post.ToneMapPass::new(
      operator=@post.ToneMapOperator::AcesFilmic,
      exposure=1.2F,
    ),
  )
  stack.push(@post.FxaaPass::new())
  assert_eq(stack.len(), 3)
  let out = stack.run(w, h, Bytes::from_array(raw))
  assert_eq(out.length(), w * h * 4)
  // Alpha channel preserved
  assert_eq(out[3], b'\xff')
}
