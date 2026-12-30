// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn clamp_byte(v : Float) -> Byte {
  let iv = if v < 0.0F {
    0
  } else if v > 255.0F {
    255
  } else {
    (v + 0.5F).to_int()
  }
  iv.to_byte()
}

///|
/// On JavaScript, `FixedArray[Byte]` is a plain Array of numbers while `Bytes`
/// is a Uint8Array; hand the conversion to the host for large frames.
#cfg(target="js")
extern "js" fn bytes_from_fixedarray(arr : FixedArray[Byte]) -> Bytes =
  #| (a) => Uint8Array.from(a)

///|
#cfg(not(target="js"))
fn bytes_from_fixedarray(arr : FixedArray[Byte]) -> Bytes {
  Bytes::from_array(arr)
}

///|
/// Open post-processing pass contract operating on tightly-packed RGBA8 buffers.
pub(open) trait PostPass {
  fn name(Self) -> String
  fn apply(Self, width : Int32, height : Int32, rgba : Bytes) -> Bytes
}

///|
/// Ordered post-processing pipeline stack.
pub struct PostStack {
  passes : Array[&PostPass]
}

///|
/// Creates an empty stack of post-processing passes.
pub fn PostStack::new() -> PostStack {
  { passes: [], }
}

///|
/// Appends a pass to the end of the stack.
pub fn PostStack::push(self : PostStack, pass : &PostPass) -> Unit {
  self.passes.push(pass)
}

///|
/// Number of passes in the stack.
pub fn PostStack::len(self : PostStack) -> Int32 {
  self.passes.length()
}

///|
/// Runs every pass in order over a tightly packed RGBA8 buffer and returns the result.
pub fn PostStack::run(
  self : PostStack,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bytes {
  let mut cur = rgba
  for p in self.passes {
    cur = p.apply(width, height, cur)
  }
  cur
}
