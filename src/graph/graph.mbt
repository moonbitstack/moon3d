// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
priv struct PassEntry {
  name : String
  reads : Array[ResourceId]
  writes : Array[ResourceId]
  keep_alive : Bool
  node : &RenderNode?
}

///|
/// Result of compiling a `FrameGraph`: execution order, culled count and alias slots.
#derive(Eq, @debug.Debug)
pub(all) struct CompiledGraph {
  order : Array[PassId]
  culled_passes : Int32
  physical_slots : Array[Int32]
  transient_count : Int32
  alias_count : Int32
}

///|
/// Declarative render-pass DAG with dead-pass culling and transient resource aliasing.
pub struct FrameGraph {
  resources : Array[ResourceDesc]
  priv passes : Array[PassEntry]
}

///|
/// Creates an empty declarative `FrameGraph`.
pub fn FrameGraph::new() -> FrameGraph {
  { resources: [], passes: [], }
}

///|
/// Registers a virtual resource and returns its handle.
pub fn FrameGraph::create_resource(
  self : FrameGraph,
  desc : ResourceDesc,
) -> ResourceId {
  let id : ResourceId = { index: self.resources.length(), }
  self.resources.push(desc)
  id
}

///|
/// Declares a render pass using `setup` to record resource reads and writes.
pub fn FrameGraph::add_pass(
  self : FrameGraph,
  name : String,
  setup : (PassBuilder) -> Unit,
  keep_alive~ : Bool = false,
  node? : &RenderNode,
) -> PassId {
  let builder = PassBuilder::new()
  setup(builder)
  let id : PassId = { index: self.passes.length(), }
  self.passes.push({
    name,
    reads: builder.reads,
    writes: builder.writes,
    keep_alive,
    node,
  })
  id
}

///|
/// Executes every live compiled pass in topological order.
pub fn FrameGraph::execute(self : FrameGraph, compiled : CompiledGraph) -> Unit {
  for pid in compiled.order {
    match self.passes[pid.index].node {
      Some(n) => n.execute()
      None => ()
    }
  }
}

///|
/// Compiles the DAG: dead-pass culling from external outputs, topological sort,
/// and greedy lifetime-interval graph coloring for transient resource aliasing.
pub fn FrameGraph::compile(self : FrameGraph) -> CompiledGraph raise {
  let pcount = self.passes.length()
  let rcount = self.resources.length()

  // Map each resource to its last writer pass index.
  let writer : Array[Int32] = Array::make(rcount, -1)
  for pi in 0..<pcount {
    for r in self.passes[pi].writes {
      if r.index >= 0 && r.index < rcount {
        writer[r.index] = pi
      }
    }
  }

  // Reverse reachability from external outputs and `keep_alive` passes.
  let live = Array::make(pcount, false)
  let stack : Array[Int32] = []
  for pi in 0..<pcount {
    let p = self.passes[pi]
    let mut is_root = p.keep_alive
    if !is_root {
      for r in p.writes {
        if r.index >= 0 && r.index < rcount && self.resources[r.index].external {
          is_root = true
        }
      }
    }
    if is_root {
      live[pi] = true
      stack.push(pi)
    }
  }
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    for r in self.passes[cur].reads {
      if r.index >= 0 && r.index < rcount {
        let w = writer[r.index]
        if w >= 0 && !live[w] {
          live[w] = true
          stack.push(w)
        }
      }
    }
  }

  // Build adjacency and indegree for live passes (writer -> reader).
  let adj : Array[Array[Int32]] = Array(capacity=pcount)
  let indeg : Array[Int32] = Array::make(pcount, 0)
  for _ in 0..<pcount {
    adj.push([])
  }
  for pi in 0..<pcount {
    if live[pi] {
      for r in self.passes[pi].reads {
        if r.index >= 0 && r.index < rcount {
          let w = writer[r.index]
          if w >= 0 && w != pi && live[w] {
            if !adj[w].contains(pi) {
              adj[w].push(pi)
              indeg[pi] = indeg[pi] + 1
            }
          }
        }
      }
    }
  }

  // Kahn's topological sort over live passes.
  let queue : Array[Int32] = []
  let mut live_count = 0
  for pi in 0..<pcount {
    if live[pi] {
      live_count = live_count + 1
      if indeg[pi] == 0 {
        queue.push(pi)
      }
    }
  }
  let order : Array[PassId] = []
  let mut head = 0
  while head < queue.length() {
    let u = queue[head]
    head = head + 1
    order.push({ index: u, })
    for v in adj[u] {
      indeg[v] = indeg[v] - 1
      if indeg[v] == 0 {
        queue.push(v)
      }
    }
  }
  if order.length() != live_count {
    fail("FrameGraph contains a dependency cycle")
  }

  // Compute transient resource lifetimes [first_use, last_use] in topological order.
  let first_use : Array[Int32] = Array::make(rcount, -1)
  let last_use : Array[Int32] = Array::make(rcount, -1)
  for step in 0..<order.length() {
    let p = self.passes[order[step].index]
    for r in p.writes {
      if r.index >= 0 && r.index < rcount && !self.resources[r.index].external {
        if first_use[r.index] < 0 {
          first_use[r.index] = step
        }
        last_use[r.index] = step
      }
    }
    for r in p.reads {
      if r.index >= 0 && r.index < rcount && !self.resources[r.index].external {
        if first_use[r.index] < 0 {
          first_use[r.index] = step
        }
        last_use[r.index] = step
      }
    }
  }

  // Greedy interval aliasing across compatible transient resources.
  let physical_slots : Array[Int32] = Array::make(rcount, -1)
  let slot_end : Array[Int32] = []
  let slot_key : Array[String] = []
  let mut transient_count = 0
  for ri in 0..<rcount {
    if !self.resources[ri].external && first_use[ri] >= 0 {
      transient_count = transient_count + 1
      let d = self.resources[ri]
      let key = "\{d.width}x\{d.height}:\{d.format_tag}"
      let start = first_use[ri]
      let end = last_use[ri]
      let mut chosen = -1
      for si in 0..<slot_end.length() {
        if slot_key[si] == key && slot_end[si] < start {
          chosen = si
          break
        }
      }
      if chosen < 0 {
        chosen = slot_end.length()
        slot_end.push(end)
        slot_key.push(key)
      } else {
        slot_end[chosen] = end
      }
      physical_slots[ri] = chosen
    }
  }
  {
    order,
    culled_passes: pcount - live_count,
    physical_slots,
    transient_count,
    alias_count: slot_end.length(),
  }
}

///|
/// Name of a declared pass.
pub fn FrameGraph::pass_name(self : FrameGraph, id : PassId) -> String {
  self.passes[id.index].name
}
