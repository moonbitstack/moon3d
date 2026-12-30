// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "WBOIT resolve is strictly order-independent" {
  let bg = @moonmath.Vec3::new(0.1F, 0.1F, 0.1F)
  let red = @moonmath.Vec3::new(1.0F, 0.0F, 0.0F)
  let blue = @moonmath.Vec3::new(0.0F, 0.0F, 1.0F)

  let b1 = @gizmo.WboitBuffer::new(4, 4)
  b1.splat(1, 1, red, 0.5F, 2.0F)
  b1.splat(1, 1, blue, 0.4F, 4.0F)
  let c1 = b1.resolve(1, 1, bg)

  let b2 = @gizmo.WboitBuffer::new(4, 4)
  b2.splat(1, 1, blue, 0.4F, 4.0F)
  b2.splat(1, 1, red, 0.5F, 2.0F)
  let c2 = b2.resolve(1, 1, bg)

  assert_true((c1.x - c2.x).abs() < 1.0e-5F)
  assert_true((c1.y - c2.y).abs() < 1.0e-5F)
  assert_true((c1.z - c2.z).abs() < 1.0e-5F)
}

///|
test "WBOIT empty pixel resolves to background" {
  let bg = @moonmath.Vec3::new(0.2F, 0.4F, 0.6F)
  let buf = @gizmo.WboitBuffer::new(2, 2)
  let r = buf.resolve(0, 0, bg)
  assert_true((r.x - bg.x).abs() < 1.0e-5F)
  assert_true((r.y - bg.y).abs() < 1.0e-5F)
  assert_true((r.z - bg.z).abs() < 1.0e-5F)
}

///|
test "TransformGizmo picks X axis and computes accurate translate delta" {
  let g = @gizmo.TransformGizmo::new(origin=@moonmath.Vec3::zero(), size=1.0F)
  let pick_ray = @moonmath.Ray3::new(
    @moonmath.Vec3::new(0.6F, 0.0F, 5.0F),
    @moonmath.Vec3::new(0.0F, 0.0F, -1.0F),
  )
  assert_eq(g.pick_axis(pick_ray), @gizmo.GizmoAxis::X)

  let start_ray = @moonmath.Ray3::new(
    @moonmath.Vec3::new(0.5F, 0.0F, 5.0F),
    @moonmath.Vec3::new(0.0F, 0.0F, -1.0F),
  )
  let cur_ray = @moonmath.Ray3::new(
    @moonmath.Vec3::new(2.0F, 0.0F, 5.0F),
    @moonmath.Vec3::new(0.0F, 0.0F, -1.0F),
  )
  let delta = g.drag_translate(@gizmo.GizmoAxis::X, start_ray, cur_ray)
  assert_true((delta.x - 1.5F).abs() < 1.0e-4F)
  assert_true(delta.y.abs() < 1.0e-4F)
  assert_true(delta.z.abs() < 1.0e-4F)
}

///|
test "drag_scale scales only selected axis" {
  let s = @gizmo.drag_scale(@gizmo.GizmoAxis::Y, 2.0F, 5.0F)
  assert_true((s.x - 1.0F).abs() < 1.0e-5F)
  assert_true((s.y - 2.5F).abs() < 1.0e-5F)
  assert_true((s.z - 1.0F).abs() < 1.0e-5F)
}

///|
test "Decal projects inside OBB and rejects outside points" {
  let d = @gizmo.Decal::new(@moonmath.Mat4::identity(), opacity=0.8F)
  match d.project_uv(@moonmath.Vec3::new(0.0F, 0.0F, 0.0F)) {
    Some((uv, w)) => {
      assert_true((uv.x - 0.5F).abs() < 1.0e-5F)
      assert_true((uv.y - 0.5F).abs() < 1.0e-5F)
      assert_true((w - 0.8F).abs() < 1.0e-5F)
    }
    None => assert_true(false)
  }
  assert_eq(d.project_uv(@moonmath.Vec3::new(1.0F, 0.0F, 0.0F)), None)
  assert_true(@gizmo.wboit_accum_wgsl.contains("fn fs_accum"))
  assert_true(@gizmo.wboit_composite_wgsl.contains("fn fs_composite"))
  assert_true(@gizmo.decal_project_wgsl.contains("fn fs_decal"))
  assert_true(@gizmo.gizmo_overlay_wgsl.contains("fn vs_main"))
}
