// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
struct CountNode {
  label : String
  hits : Array[String]
}

///|
impl @graph.RenderNode for CountNode with fn pass_name(self) {
  self.label
}

///|
impl @graph.RenderNode for CountNode with fn execute(self) {
  self.hits.push(self.label)
}

///|
test "FrameGraph culls dead passes, sorts topologically and aliases transients" {
  let fg = @graph.FrameGraph::new()
  let hits : Array[String] = []
  let r0 = fg.create_resource(@graph.ResourceDesc::transient("hdr0", 64, 64))
  let r1 = fg.create_resource(@graph.ResourceDesc::transient("hdr1", 64, 64))
  let r2 = fg.create_resource(@graph.ResourceDesc::transient("hdr2", 64, 64))
  let r3 = fg.create_resource(@graph.ResourceDesc::transient("hdr3", 64, 64))
  let dead_r = fg.create_resource(
    @graph.ResourceDesc::transient("dead", 64, 64),
  )
  let backbuf = fg.create_resource(
    @graph.ResourceDesc::external("back", 64, 64),
  )

  ignore(
    fg.add_pass("unused-debug", fn(b) { b.write(dead_r) }, node={
      label: "unused-debug",
      hits,
    }),
  )
  ignore(
    fg.add_pass("gbuf", fn(b) { b.write(r0) }, node={ label: "gbuf", hits, }),
  )
  ignore(
    fg.add_pass(
      "bloom-a",
      fn(b) {
        b.read(r0)
        b.write(r1)
      },
      node={ label: "bloom-a", hits, },
    ),
  )
  ignore(
    fg.add_pass(
      "bloom-b",
      fn(b) {
        b.read(r1)
        b.write(r2)
      },
      node={ label: "bloom-b", hits, },
    ),
  )
  ignore(
    fg.add_pass(
      "ao",
      fn(b) {
        b.read(r2)
        b.write(r3)
      },
      node={ label: "ao", hits, },
    ),
  )
  ignore(
    fg.add_pass(
      "present",
      fn(b) {
        b.read(r3)
        b.write(backbuf)
      },
      node={ label: "present", hits, },
    ),
  )

  let compiled = try! fg.compile()
  assert_eq(compiled.culled_passes, 1)
  assert_eq(compiled.order.length(), 5)
  assert_eq(compiled.transient_count, 4)
  // 4 sequential transients compress into <= 2 physical slots (>= 50% savings).
  assert_true(compiled.alias_count <= 2)

  fg.execute(compiled)
  assert_eq(hits, ["gbuf", "bloom-a", "bloom-b", "ao", "present"])
}
