// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Large-mesh index container supporting both 16-bit and 32-bit (>65,535 vertices) meshes.
#derive(Eq, @debug.Debug)
pub(all) enum IndexBuffer {
  U16(Array[UInt16])
  U32(Array[UInt32])
}

///|
/// Number of indices in the buffer.
pub fn IndexBuffer::len(self : IndexBuffer) -> Int32 {
  match self {
    U16(a) => a.length()
    U32(a) => a.length()
  }
}

///|
/// Returns true when the buffer stores 32-bit indices (>65,535 vertices).
pub fn IndexBuffer::is_u32(self : IndexBuffer) -> Bool {
  match self {
    U32(_) => true
    U16(_) => false
  }
}

///|
/// Reads index at `i` widened to `Int32`.
pub fn IndexBuffer::at_int(self : IndexBuffer, i : Int32) -> Int32 {
  match self {
    U16(a) => a[i].to_int()
    U32(a) => a[i].reinterpret_as_int()
  }
}

///|
/// Extended vertex carrying tangent (XYZ + handedness), secondary UV, and vertex colour.
#derive(Eq, @debug.Debug)
pub(all) struct VertexEx {
  base : Vertex3D
  tangent : @moonmath.Vec4
  uv1 : @moonmath.Vec2
  color : @moonmath.Vec4
}

///|
/// Creates an extended vertex with sensible defaults for tangent, uv1, and white colour.
pub fn VertexEx::new(
  base : Vertex3D,
  tangent~ : @moonmath.Vec4 = @moonmath.Vec4::new(1.0F, 0.0F, 0.0F, 1.0F),
  uv1~ : @moonmath.Vec2 = @moonmath.Vec2::zero(),
  color~ : @moonmath.Vec4 = @moonmath.Vec4::new(1.0F, 1.0F, 1.0F, 1.0F),
) -> VertexEx {
  { base, tangent, uv1, color, }
}

///|
/// Large indexed triangle mesh supporting >65,535 vertices via `IndexBuffer::U32`.
#derive(Eq, @debug.Debug)
pub(all) struct LargeMesh {
  vertices : Array[VertexEx]
  indices : IndexBuffer
  bounds : @moonmath.Aabb3
}

///|
/// Creates a `LargeMesh` and computes its local AABB.
pub fn LargeMesh::new(
  vertices : Array[VertexEx],
  indices : IndexBuffer,
) -> LargeMesh {
  let pts = FixedArray::makei(vertices.length(), fn(i) {
    vertices[i].base.position
  })
  let bounds = match @moonmath.Aabb3::from_points(pts) {
    Some(b) => b
    None => @moonmath.Aabb3::empty()
  }
  { vertices, indices, bounds, }
}

///|
/// Number of triangles in the `LargeMesh`.
pub fn LargeMesh::triangle_count(self : LargeMesh) -> Int32 {
  self.indices.len() / 3
}

///|
/// Promotes a standard `Mesh` into a `LargeMesh` with computed tangents and white vertex colour.
pub fn LargeMesh::from_mesh(mesh : Mesh, use_u32~ : Bool = false) -> LargeMesh {
  let tangents = mesh.compute_tangents()
  let verts : Array[VertexEx] = Array::makei(mesh.vertices.length(), fn(i) {
    VertexEx::new(mesh.vertices[i], tangent=tangents[i])
  })
  let indices = if use_u32 {
    let arr : Array[UInt32] = Array::makei(mesh.indices.length(), fn(i) {
      mesh.indices[i].to_int().reinterpret_as_uint()
    })
    IndexBuffer::U32(arr)
  } else {
    IndexBuffer::U16(mesh.indices)
  }
  LargeMesh::new(verts, indices)
}

///|
/// Recomputes orthonormal vertex tangents (XYZ + W handedness) on a `LargeMesh`.
pub fn LargeMesh::compute_tangents(self : LargeMesh) -> Array[@moonmath.Vec4] {
  let n = self.vertices.length()
  let tan1 = Array::make(n, @moonmath.Vec3::zero())
  let tan2 = Array::make(n, @moonmath.Vec3::zero())
  let idx_len = self.indices.len()
  let mut k = 0
  while k + 2 < idx_len {
    let i0 = self.indices.at_int(k)
    let i1 = self.indices.at_int(k + 1)
    let i2 = self.indices.at_int(k + 2)
    if i0 >= 0 && i0 < n && i1 >= 0 && i1 < n && i2 >= 0 && i2 < n {
      let v0 = self.vertices[i0].base
      let v1 = self.vertices[i1].base
      let v2 = self.vertices[i2].base
      let e1 = v1.position - v0.position
      let e2 = v2.position - v0.position
      let du1 = v1.uv.x - v0.uv.x
      let dv1 = v1.uv.y - v0.uv.y
      let du2 = v2.uv.x - v0.uv.x
      let dv2 = v2.uv.y - v0.uv.y
      let det = du1 * dv2 - du2 * dv1
      if det.abs() > 1.0e-8F {
        let inv = 1.0F / det
        let sdir = (e1.scale(dv2) - e2.scale(dv1)).scale(inv)
        let tdir = (e2.scale(du1) - e1.scale(du2)).scale(inv)
        tan1[i0] = tan1[i0] + sdir
        tan1[i1] = tan1[i1] + sdir
        tan1[i2] = tan1[i2] + sdir
        tan2[i0] = tan2[i0] + tdir
        tan2[i1] = tan2[i1] + tdir
        tan2[i2] = tan2[i2] + tdir
      }
    }
    k = k + 3
  }
  let out : Array[@moonmath.Vec4] = Array(capacity=n)
  for i in 0..<n {
    let nrm = self.vertices[i].base.normal.normalize_or(
      @moonmath.Vec3::unit_y(),
    )
    let t = tan1[i]
    let ortho = (t - nrm.scale(nrm.dot(t))).normalize_or(
      @moonmath.Vec3::unit_x(),
    )
    let w = if nrm.cross(t).dot(tan2[i]) < 0.0F { -1.0F } else { 1.0F }
    out.push(@moonmath.Vec4::new(ortho.x, ortho.y, ortho.z, w))
  }
  out
}

///|
/// GPU-compatible indirect indexed draw argument record (`MultiDrawIndirect`).
#derive(Eq, @debug.Debug)
pub(all) struct IndirectDrawCmd {
  index_count : UInt32
  instance_count : UInt32
  first_index : UInt32
  base_vertex : Int32
  first_instance : UInt32
}

///|
/// Builds `IndirectDrawCmd` records for a sequence of draw batches.
pub fn build_indirect_commands(
  batches : Array[DrawBatch],
) -> Array[IndirectDrawCmd] {
  let out : Array[IndirectDrawCmd] = Array(capacity=batches.length())
  let mut first_instance = 0U
  for b in batches {
    let ic = (b.mesh_key * 3).reinterpret_as_uint()
    let inst = b.node_ids.length().reinterpret_as_uint()
    out.push({
      index_count: ic,
      instance_count: inst,
      first_index: 0U,
      base_vertex: 0,
      first_instance,
    })
    first_instance = first_instance + inst
  }
  out
}

///|
/// Grouped indirect-draw batch sharing one mesh and material key.
#derive(Eq, @debug.Debug)
pub(all) struct DrawBatch {
  mesh_key : Int32
  material_name : String
  node_ids : Array[Int32]
}

///|
/// Groups visible scene nodes with matching `(material_name, triangle_count)` into draw batches.
pub fn batch_visible_nodes(
  scene : Scene,
  visible : Array[Int32],
) -> Array[DrawBatch] {
  let batches : Array[DrawBatch] = []
  let index_map : Map[String, Int32] = Map([])
  for id in visible {
    if id >= 0 && id < scene.nodes.length() {
      let node = scene.nodes[id]
      match node.mesh {
        Some(m) => {
          let tri = m.triangle_count()
          let key = "\{node.material_name}#\{tri}"
          match index_map.get(key) {
            Some(bi) => batches[bi].node_ids.push(id)
            None => {
              let bi = batches.length()
              index_map[key] = bi
              batches.push({
                mesh_key: tri,
                material_name: node.material_name,
                node_ids: [id],
              })
            }
          }
        }
        None => ()
      }
    }
  }
  batches
}
