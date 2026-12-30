// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Scene::from_glb and mesh_from_gltf assemble sample triangle GLB into 3D scene" {
  let glb = @moongltf.sample_triangle_glb()
  let gltf = @moongltf.load_glb(glb)
  let mesh = @scene.mesh_from_gltf(gltf, 0)
  assert_eq(mesh.triangle_count(), 1)
  // Sample triangle omits NORMAL, so flat geometric normal is computed along +Z
  assert_true(mesh.vertices[0].normal.z > 0.9F)

  let scene = @scene.Scene::from_glb(glb)
  assert_eq(scene.nodes.length(), 1)
  let cam = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.25F, 0.25F, 2.0F),
    target=@moonmath.Vec3::new(0.25F, 0.25F, 0.0F),
  )
  let hits = scene.pick_ray(cam.screen_ray(0.0F, 0.0F))
  assert_eq(hits.length(), 1)
  let pass = scene.to_pass3d(
    "gltf-pass",
    @moonmath.Rect::new(
      @moonmath.Vec2::zero(),
      @moonmath.Vec2::new(320.0F, 240.0F),
    ),
    cam,
  )
  assert_eq(pass.id, "gltf-pass")
}

///|
test "GltfSceneLoader loads registered GLB and rejects missing or malformed inputs" {
  let loader = @scene.GltfSceneLoader::new()
  loader.register("tri.glb", @moongltf.sample_triangle_glb())
  let scene = @scene.Scene::new()
  let ids = scene.load_with(loader, "tri.glb")
  assert_eq(ids.length(), 1)

  let mut missing_failed = false
  ignore(scene.load_with(loader, "missing.glb")) catch {
    _ => missing_failed = true
  }
  assert_true(missing_failed)

  let mut bad_glb_failed = false
  ignore(@scene.Scene::from_glb(b"not-a-glb")) catch {
    _ => bad_glb_failed = true
  }
  assert_true(bad_glb_failed)
}

///|
test "Scene::from_gltf preserves node hierarchy TRS and detects cycles" {
  let json =
    #|{
    #|  "asset": {"version": "2.0"},
    #|  "scene": 0,
    #|  "scenes": [{"nodes": [0]}],
    #|  "nodes": [
    #|    {"name": "parent", "translation": [1.0, 2.0, 3.0], "children": [1]},
    #|    {"name": "child", "scale": [2.0, 2.0, 2.0]}
    #|  ],
    #|  "materials": [
    #|    {"name": "steel", "pbrMetallicRoughness": {"baseColorFactor": [0.5, 0.5, 0.6, 1.0], "metallicFactor": 0.9, "roughnessFactor": 0.2}}
    #|  ]
    #|}
  let gltf = @moongltf.load_json(json)
  let scene = @scene.Scene::from_gltf(gltf)
  assert_eq(scene.nodes.length(), 2)
  assert_eq(scene.nodes[0].name, "parent")
  assert_eq(scene.nodes[1].parent, Some(0))
  assert_true(scene.materials.get("steel") is Some(_))

  let cycle_json =
    #|{
    #|  "asset": {"version": "2.0"},
    #|  "scene": 0,
    #|  "scenes": [{"nodes": [0]}],
    #|  "nodes": [
    #|    {"name": "a", "children": [1]},
    #|    {"name": "b", "children": [0]}
    #|  ]
    #|}
  let mut cycle_caught = false
  try {
    let cyclic = @moongltf.load_json(cycle_json)
    ignore(@scene.Scene::from_gltf(cyclic))
  } catch {
    _ => cycle_caught = true
  }
  assert_true(cycle_caught)
}
