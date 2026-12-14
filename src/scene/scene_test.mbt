// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
struct MockGltfLoader {}

///|
impl @scene.SceneLoader for MockGltfLoader with fn load_asset(_self, source) {
  let mat : &@material.Material = @material.PbrMaterial::new(
    albedo=@moonrgba.Color::rgb(230, 180, 60),
    metallic=0.9F,
    roughness=0.25F,
  )
  @scene.SceneAsset::new(meshes=[(source, @scene.Mesh::cube(size=1.5F))], materials=[
    ("gold", mat),
  ])
}

///|
test "Mesh primitives and Scene BVH culling and picking" {
  let cube = @scene.Mesh::cube(size=2.0F)
  assert_eq(cube.triangle_count(), 12)
  let sphere = @scene.Mesh::uv_sphere(radius=1.0F, stacks=6, slices=12)
  assert_true(sphere.triangle_count() > 20)
  let plane = @scene.Mesh::plane(size=10.0F)
  assert_eq(plane.triangle_count(), 2)
  let quad = @scene.Mesh::quad(width=2.0F, height=1.0F)
  assert_eq(quad.triangle_count(), 2)

  let scene = @scene.Scene::new()
  let parent = scene.add_node(
    "root",
    transform=@scene.Transform::from_translation(
      @moonmath.Vec3::new(0.0F, 0.0F, 0.0F),
    ),
  )
  let child = scene.add_node(
    "cube",
    parent=Some(parent),
    transform=@scene.Transform::from_translation(
      @moonmath.Vec3::new(0.0F, 0.0F, -2.0F),
    ),
    mesh=Some(cube),
  )
  let cam = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
    target=@moonmath.Vec3::zero(),
  )
  let vis = scene.visible_nodes(cam.frustum().unwrap())
  assert_true(vis.contains(child))
  let hits = scene.pick_ray(cam.screen_ray(0.0F, 0.0F))
  assert_eq(hits.length(), 1)
  assert_eq(hits[0].1, child)

  let pass = scene.to_pass3d(
    "main-3d",
    @moonmath.Rect::new(
      @moonmath.Vec2::zero(),
      @moonmath.Vec2::new(640.0F, 480.0F),
    ),
    cam,
  )
  assert_eq(pass.id, "main-3d")
}

///|
test "SceneLoader glTF seam populates scene" {
  let scene = @scene.Scene::new()
  let ids = try! scene.load_with(MockGltfLoader::{ }, "helmet.glb")
  assert_eq(ids.length(), 1)
  assert_true(scene.materials.get("gold") is Some(_))
}
