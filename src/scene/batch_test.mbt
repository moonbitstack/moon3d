// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "LargeMesh accepts U32 index buffer and groups draw batches" {
  let v = @scene.VertexEx::new(
    @scene.Vertex3D::new(
      @moonmath.Vec3::zero(),
      @moonmath.Vec3::unit_y(),
      @moonmath.Vec2::zero(),
    ),
  )
  let lm = @scene.LargeMesh::new(
    [v, v, v],
    @scene.IndexBuffer::U32([0U, 1U, 2U]),
  )
  assert_eq(lm.triangle_count(), 1)

  let s = @scene.Scene::new()
  let m = @scene.Mesh::cube()
  let n0 = s.add_node("a", mesh=m, material_name="default")
  let n1 = s.add_node("b", mesh=m, material_name="default")
  let batches = @scene.batch_visible_nodes(s, [n0, n1])
  assert_eq(batches.length(), 1)
  assert_eq(batches[0].node_ids.length(), 2)

  let promoted = @scene.LargeMesh::from_mesh(m, use_u32=true)
  assert_true(promoted.indices.is_u32())
  assert_eq(promoted.triangle_count(), m.triangle_count())
  let tangents = promoted.compute_tangents()
  assert_eq(tangents.length(), promoted.vertices.length())

  let cmds = @scene.build_indirect_commands(batches)
  assert_eq(cmds.length(), 1)
  assert_eq(cmds[0].instance_count, 2U)
  assert_eq(cmds[0].index_count, (m.triangle_count() * 3).reinterpret_as_uint())
  assert_true(@scene.hiz_cull_wgsl.contains("fn cs_cull"))
}
