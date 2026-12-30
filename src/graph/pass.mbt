// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Opaque handle to a virtual resource managed by a `FrameGraph`.
#derive(Eq, @debug.Debug, Hash)
pub(all) struct ResourceId {
  index : Int32
}

///|
/// Opaque handle to a declared render pass inside a `FrameGraph`.
#derive(Eq, @debug.Debug, Hash)
pub(all) struct PassId {
  index : Int32
}

///|
/// Descriptor for a transient or external texture resource.
#derive(Eq, @debug.Debug)
pub(all) struct ResourceDesc {
  name : String
  width : Int32
  height : Int32
  format_tag : String
  external : Bool
}

///|
/// Creates a transient texture descriptor that participates in memory aliasing.
pub fn ResourceDesc::transient(
  name : String,
  width : Int32,
  height : Int32,
  format_tag~ : String = "rgba16f",
) -> ResourceDesc {
  { name, width, height, format_tag, external: false, }
}

///|
/// Creates an external resource descriptor (e.g. swapchain or readback target).
pub fn ResourceDesc::external(
  name : String,
  width : Int32,
  height : Int32,
  format_tag~ : String = "rgba8",
) -> ResourceDesc {
  { name, width, height, format_tag, external: true, }
}

///|
/// Open seam for custom render passes scheduled by `FrameGraph`.
pub(open) trait RenderNode {
  fn pass_name(Self) -> String
  fn execute(Self) -> Unit
}

///|
/// Builder passed to a render pass to declare resource reads and writes.
pub struct PassBuilder {
  reads : Array[ResourceId]
  writes : Array[ResourceId]
}

///|
/// Creates an empty pass builder.
pub fn PassBuilder::new() -> PassBuilder {
  { reads: [], writes: [], }
}

///|
/// Declares that this pass reads `res`.
pub fn PassBuilder::read(self : PassBuilder, res : ResourceId) -> Unit {
  if !self.reads.contains(res) {
    self.reads.push(res)
  }
}

///|
/// Declares that this pass writes `res`.
pub fn PassBuilder::write(self : PassBuilder, res : ResourceId) -> Unit {
  if !self.writes.contains(res) {
    self.writes.push(res)
  }
}
