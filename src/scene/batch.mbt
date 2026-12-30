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
