// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Local TRS transform.
#derive(Eq, @debug.Debug)
pub(all) struct Transform {
  position : @moonmath.Vec3
  rotation : @moonmath.Quat
  scale : @moonmath.Vec3
}

///|
/// Identity TRS transform.
pub fn Transform::identity() -> Transform {
  {
    position: @moonmath.Vec3::zero(),
    rotation: @moonmath.Quat::identity(),
    scale: @moonmath.Vec3::one(),
  }
}

///|
/// Transform with only a translation and unit rotation and scale.
pub fn Transform::from_translation(position : @moonmath.Vec3) -> Transform {
  {
    position,
    rotation: @moonmath.Quat::identity(),
    scale: @moonmath.Vec3::one(),
  }
}

///|
/// Converts the TRS transform into a 4×4 matrix.
pub fn Transform::to_mat4(self : Transform) -> @moonmath.Mat4 {
  @moonmath.Affine3::from_trs(
    @moonmath.Trs::new(self.position, self.rotation, self.scale),
  ).to_mat4()
}

///|
/// A node in the 3D scene graph.
#derive(Eq, @debug.Debug)
pub(all) struct SceneNode {
  id : Int32
  name : String
  parent : Int32?
  mut transform : Transform
  mut mesh : Mesh?
  mut material_name : String
  children : Array[Int32]
  mut visible : Bool
}

///|
/// Hierarchical 3D scene graph with BVH spatial index for culling and picking.
pub struct Scene {
  nodes : Array[SceneNode]
  materials : @material.MaterialRegistry
}

///|
/// Creates an empty scene with a default PBR material registered.
pub fn Scene::new() -> Scene {
  let materials = @material.MaterialRegistry::new()
  materials.register("default", @material.PbrMaterial::new())
  { nodes: [], materials, }
}

///|
/// Adds a node under an optional parent and returns its id; a parent must name an earlier id.
pub fn Scene::add_node(
  self : Scene,
  name : String,
  parent? : Int32,
  transform~ : Transform = Transform::identity(),
  mesh? : Mesh,
  material_name~ : String = "default",
  visible~ : Bool = true,
) -> Int32 {
  let id = self.nodes.length()
  let node : SceneNode = {
    id,
    name,
    parent,
    transform,
    mesh,
    material_name,
    children: [],
    visible,
  }
  self.nodes.push(node)
  match parent {
    Some(pid) => if pid >= 0 && pid < id { self.nodes[pid].children.push(id) }
    None => ()
  }
  id
}

///|
/// World matrix of a node, composing every parent's local transform.
pub fn Scene::world_transform(self : Scene, id : Int32) -> @moonmath.Mat4 {
  if id < 0 || id >= self.nodes.length() {
    return @moonmath.Mat4::identity()
  }
  let node = self.nodes[id]
  let local_m = node.transform.to_mat4()
  match node.parent {
    Some(pid) => self.world_transform(pid) * local_m
    None => local_m
  }
}

///|
/// World-space AABB of a node's mesh, or None for nodes without geometry.
pub fn Scene::world_bounds(self : Scene, id : Int32) -> @moonmath.Aabb3? {
  if id < 0 || id >= self.nodes.length() {
    return None
  }
  match self.nodes[id].mesh {
    Some(m) => Some(m.bounds.transform(self.world_transform(id)))
    None => None
  }
}

///|
/// Builds a Bvh3 over the world bounds of every visible mesh node.
pub fn Scene::build_bvh(self : Scene) -> @spatial.Bvh3[Int32] {
  let entries : Array[(@moonmath.Aabb3, Int32)] = []
  for i = 0; i < self.nodes.length(); i = i + 1 {
    if self.nodes[i].visible {
      match self.world_bounds(i) {
        Some(b) => entries.push((b, i))
        None => ()
      }
    }
  }
  @spatial.Bvh3::build(entries)
}

///|
/// Return IDs of visible mesh nodes whose world bounds intersect the camera frustum.
pub fn Scene::visible_nodes(
  self : Scene,
  frustum : @moonmath.Frustum,
) -> Array[Int32] {
  let bvh = self.build_bvh()
  let candidates = match bvh.bounds() {
    Some(b) => bvh.query_aabb(b)
    None => []
  }
  let out : Array[Int32] = []
  for id in candidates {
    match self.world_bounds(id) {
      Some(wb) => if frustum.intersects_aabb(wb) { out.push(id) }
      None => ()
    }
  }
  out
}

///|
/// Ray-cast against visible scene node bounds, sorted nearest-first.
pub fn Scene::pick_ray(
  self : Scene,
  ray : @moonmath.Ray3,
  max_t~ : Float = 1000.0F,
) -> Array[(Float, Int32)] {
  self.build_bvh().query_ray(ray, max_t~)
}

///|
/// Export a moonsurf Pass3D surface specification from this scene and camera.
pub fn Scene::to_pass3d(
  _self : Scene,
  id : String,
  viewport : @moonmath.Rect,
  camera : @camera.Camera,
  clear_color~ : @moonrgba.Color = @moonrgba.Color::rgb(18, 22, 30),
  scene_tag~ : String = "moon3d",
) -> @spec.Pass3D {
  @spec.Pass3D::new(
    id,
    viewport,
    clear_color~,
    view=camera.view_matrix(),
    proj=camera.projection_matrix(),
    scene_tag~,
  )
}

///|
/// Decoupled asset payload returned by glTF or custom scene loaders.
pub struct SceneAsset {
  meshes : Array[(String, Mesh)]
  materials : Array[(String, &@material.Material)]
}

///|
/// Creates a loader result from named meshes and named materials.
pub fn SceneAsset::new(
  meshes~ : Array[(String, Mesh)] = [],
  materials~ : Array[(String, &@material.Material)] = [],
) -> SceneAsset {
  { meshes, materials, }
}

///|
/// Open seam for external asset loaders (e.g. moongltf).
pub(open) trait SceneLoader {
  fn load_asset(Self, source : String) -> SceneAsset raise
}

///|
/// Populate a scene from any SceneLoader implementation.
pub fn Scene::load_with(
  self : Scene,
  loader : &SceneLoader,
  source : String,
) -> Array[Int32] raise {
  let asset = loader.load_asset(source)
  for pair in asset.materials {
    self.materials.register(pair.0, pair.1)
  }
  let ids : Array[Int32] = []
  for i = 0; i < asset.meshes.length(); i = i + 1 {
    let (name, mesh) = asset.meshes[i]
    let mat_name = if i < asset.materials.length() {
      asset.materials[i].0
    } else {
      "default"
    }
    ids.push(self.add_node(name, mesh~, material_name=mat_name))
  }
  ids
}
