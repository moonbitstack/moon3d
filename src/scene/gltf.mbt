// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn f32(v : Double) -> Float {
  Float::from_double(v)
}

///|
fn clamp01(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn flat_normal(
  a : @moonmath.Vec3,
  b : @moonmath.Vec3,
  c : @moonmath.Vec3,
) -> @moonmath.Vec3 {
  let e1 = b.sub(a)
  let e2 = c.sub(a)
  let n = e1.cross(e2)
  if n.length_squared() > 1.0e-12F {
    n.normalize()
  } else {
    @moonmath.Vec3::new(0.0F, 1.0F, 0.0F)
  }
}

///|
/// Converts a glTF mesh at `mesh_index` into a `moon3d` `Mesh`, merging all
/// triangle primitives, validating index bounds, and computing flat triangle
/// normals when `NORMAL` is omitted.
pub fn mesh_from_gltf(gltf : @moongltf.Gltf, mesh_index : Int32) -> Mesh raise {
  let idx = mesh_index.to_int()
  if idx < 0 || idx >= gltf.meshes.length() {
    fail("gltf mesh index out of range: \{mesh_index}")
  }
  let gmesh = gltf.meshes[idx]
  if gmesh.primitives.is_empty() {
    fail("gltf mesh \{mesh_index} has no primitives")
  }
  let vertices : Array[Vertex3D] = []
  let indices : Array[UInt16] = []
  for prim in gmesh.primitives {
    let pos_acc = match prim.attributes.get("POSITION") {
      Some(a) => a
      None => fail("gltf primitive missing POSITION attribute")
    }
    let pos_f = @moongltf.read_accessor_f32(gltf, pos_acc)
    if pos_f.length() < 3 || pos_f.length() % 3 != 0 {
      fail("gltf POSITION accessor must have 3*N floats")
    }
    let vcount = pos_f.length() / 3
    let base_vertex = vertices.length()
    if base_vertex + vcount > 65535 {
      fail("gltf merged mesh exceeds UInt16 vertex index capacity")
    }
    let has_normal = match prim.attributes.get("NORMAL") {
      Some(na) => {
        let nf = @moongltf.read_accessor_f32(gltf, na)
        nf.length() == vcount * 3
      }
      None => false
    }
    let norm_f : Array[Float] = match prim.attributes.get("NORMAL") {
      Some(na) =>
        if has_normal {
          @moongltf.read_accessor_f32(gltf, na)
        } else {
          []
        }
      None => []
    }
    let has_uv = match prim.attributes.get("TEXCOORD_0") {
      Some(ta) => {
        let tf = @moongltf.read_accessor_f32(gltf, ta)
        tf.length() == vcount * 2
      }
      None => false
    }
    let uv_f : Array[Float] = match prim.attributes.get("TEXCOORD_0") {
      Some(ta) =>
        if has_uv {
          @moongltf.read_accessor_f32(gltf, ta)
        } else {
          []
        }
      None => []
    }
    let prim_verts : Array[Vertex3D] = []
    for i in 0..<vcount {
      let p = @moonmath.Vec3::new(
        pos_f[i * 3],
        pos_f[i * 3 + 1],
        pos_f[i * 3 + 2],
      )
      let n = if has_normal {
        let raw = @moonmath.Vec3::new(
          norm_f[i * 3],
          norm_f[i * 3 + 1],
          norm_f[i * 3 + 2],
        )
        if raw.length_squared() > 1.0e-12F {
          raw.normalize()
        } else {
          @moonmath.Vec3::new(0.0F, 1.0F, 0.0F)
        }
      } else {
        @moonmath.Vec3::new(0.0F, 1.0F, 0.0F)
      }
      let uv = if has_uv {
        @moonmath.Vec2::new(uv_f[i * 2], uv_f[i * 2 + 1])
      } else {
        @moonmath.Vec2::zero()
      }
      prim_verts.push(Vertex3D::new(p, n, uv))
    }
    let prim_indices : Array[Int32] = match prim.indices {
      Some(ia) => {
        if ia < 0 || ia >= gltf.accessors.length() {
          fail("gltf index accessor out of range: \{ia}")
        }
        let acc = gltf.accessors[ia]
        let raw : Array[Int32] = if acc.component_type == 5125 {
          let u32s = @moongltf.read_accessor_u32(gltf, ia)
          let out : Array[Int32] = []
          for u in u32s {
            out.push(u.reinterpret_as_int())
          }
          out
        } else {
          let u16s = @moongltf.read_accessor_u16(gltf, ia)
          let out : Array[Int32] = []
          for u in u16s {
            out.push(u.to_int())
          }
          out
        }
        for idx_val in raw {
          if idx_val < 0 || idx_val >= vcount {
            fail("gltf index \{idx_val} out of vertex bounds \{vcount}")
          }
        }
        raw
      }
      None => {
        let out : Array[Int32] = []
        for i in 0..<vcount {
          out.push(i)
        }
        out
      }
    }
    if !has_normal {
      let mut k = 0
      while k + 2 < prim_indices.length() {
        let i0 = prim_indices[k]
        let i1 = prim_indices[k + 1]
        let i2 = prim_indices[k + 2]
        let n = flat_normal(
          prim_verts[i0].position,
          prim_verts[i1].position,
          prim_verts[i2].position,
        )
        prim_verts[i0] = Vertex3D::new(
          prim_verts[i0].position,
          n,
          prim_verts[i0].uv,
        )
        prim_verts[i1] = Vertex3D::new(
          prim_verts[i1].position,
          n,
          prim_verts[i1].uv,
        )
        prim_verts[i2] = Vertex3D::new(
          prim_verts[i2].position,
          n,
          prim_verts[i2].uv,
        )
        k = k + 3
      }
    }
    for v in prim_verts {
      vertices.push(v)
    }
    for local_idx in prim_indices {
      indices.push((base_vertex + local_idx).to_uint16())
    }
  }
  Mesh::new(vertices, indices)
}

///|
fn node_transform(node : @moongltf.Node) -> Transform {
  let pos = if node.translation.length() >= 3 {
    @moonmath.Vec3::new(
      f32(node.translation[0]),
      f32(node.translation[1]),
      f32(node.translation[2]),
    )
  } else {
    @moonmath.Vec3::zero()
  }
  let rot = if node.rotation.length() >= 4 {
    let q = @moonmath.Quat::new(
      f32(node.rotation[0]),
      f32(node.rotation[1]),
      f32(node.rotation[2]),
      f32(node.rotation[3]),
    )
    if q.length_squared() > 1.0e-12F {
      q.normalize()
    } else {
      @moonmath.Quat::identity()
    }
  } else {
    @moonmath.Quat::identity()
  }
  let scl = if node.scale.length() >= 3 {
    @moonmath.Vec3::new(
      f32(node.scale[0]),
      f32(node.scale[1]),
      f32(node.scale[2]),
    )
  } else {
    @moonmath.Vec3::one()
  }
  { position: pos, rotation: rot, scale: scl, }
}

///|
fn mount_gltf_node(
  scene : Scene,
  gltf : @moongltf.Gltf,
  meshes : Array[Mesh],
  mat_names : Array[String],
  node_idx : Int32,
  parent : Int32?,
  visited : Map[Int32, Bool],
) -> Unit raise {
  if node_idx < 0 || node_idx >= gltf.nodes.length() {
    fail("gltf node index out of range: \{node_idx}")
  }
  if visited.contains(node_idx) {
    fail("gltf node hierarchy contains a cycle at node \{node_idx}")
  }
  visited[node_idx] = true
  let gnode = gltf.nodes[node_idx]
  let name = match gnode.name {
    Some(n) => n
    None => "node_\{node_idx}"
  }
  let mesh : Mesh? = match gnode.mesh {
    Some(mi) => {
      let m = mi.to_int()
      if m < 0 || m >= meshes.length() {
        fail("gltf node \{node_idx} references invalid mesh \{mi}")
      }
      Some(meshes[m])
    }
    None => None
  }
  let mat_name = match gnode.mesh {
    Some(mi) => {
      let m = mi.to_int()
      let gmesh = gltf.meshes[m]
      if !gmesh.primitives.is_empty() {
        match gmesh.primitives[0].material {
          Some(mat_i) => {
            let k = mat_i.to_int()
            if k >= 0 && k < mat_names.length() {
              mat_names[k]
            } else {
              "default"
            }
          }
          None => "default"
        }
      } else {
        "default"
      }
    }
    None => "default"
  }
  let id = scene.add_node(
    name,
    parent?,
    transform=node_transform(gnode),
    mesh?,
    material_name=mat_name,
  )
  for child in gnode.children {
    mount_gltf_node(
      scene,
      gltf,
      meshes,
      mat_names,
      child.to_int(),
      Some(id),
      visited,
    )
  }
}

///|
/// Assembles a `moon3d` `Scene` from a parsed `@moongltf.Gltf` document,
/// converting PBR materials, meshes, and the node transform hierarchy.
pub fn Scene::from_gltf(gltf : @moongltf.Gltf) -> Scene raise {
  let scene = Scene::new()
  let mat_names : Array[String] = []
  for i in 0..<gltf.materials.length() {
    let gmat = gltf.materials[i]
    let mname = match gmat.name {
      Some(n) => n
      None => "gltf_mat_\{i}"
    }
    let bc = gmat.pbr.base_color_factor
    let r = if bc.length() >= 1 { clamp01(bc[0]) } else { 1.0 }
    let g = if bc.length() >= 2 { clamp01(bc[1]) } else { 1.0 }
    let b = if bc.length() >= 3 { clamp01(bc[2]) } else { 1.0 }
    let a = if bc.length() >= 4 { clamp01(bc[3]) } else { 1.0 }
    let albedo = @moonrgba.Color::srgb(r, g, b, alpha=a)
    let mat : &@material.Material = @material.PbrMaterial::new(
      albedo~,
      metallic=f32(clamp01(gmat.pbr.metallic_factor)),
      roughness=f32(clamp01(gmat.pbr.roughness_factor)),
    )
    scene.materials.register(mname, mat)
    mat_names.push(mname)
  }
  let meshes : Array[Mesh] = []
  for i in 0..<gltf.meshes.length() {
    meshes.push(mesh_from_gltf(gltf, i))
  }
  let roots : Array[Int32] = if !gltf.scenes.is_empty() {
    let sidx = match gltf.scene {
      Some(s) => {
        let si = s.to_int()
        if si >= 0 && si < gltf.scenes.length() {
          si
        } else {
          0
        }
      }
      None => 0
    }
    gltf.scenes[sidx].nodes
  } else {
    let out : Array[Int32] = []
    for i in 0..<gltf.nodes.length() {
      out.push(i)
    }
    out
  }
  let visited : Map[Int32, Bool] = Map([])
  for r in roots {
    mount_gltf_node(scene, gltf, meshes, mat_names, r.to_int(), None, visited)
  }
  scene
}

///|
/// Parses a binary `.glb` payload and assembles a `moon3d` `Scene`.
pub fn Scene::from_glb(bytes : BytesView) -> Scene raise {
  let gltf = @moongltf.load_glb(bytes)
  Scene::from_gltf(gltf)
}

///|
/// `SceneLoader` implementation backed by in-memory `.glb` byte payloads
/// registered by URI.
pub struct GltfSceneLoader {
  sources : Map[String, Bytes]
}

///|
/// Creates an empty loader; sources are registered by name before loading.
pub fn GltfSceneLoader::new() -> GltfSceneLoader {
  { sources: Map([]), }
}

///|
/// Adds the bytes of one glTF JSON or GLB source under `source`.
pub fn GltfSceneLoader::register(
  self : GltfSceneLoader,
  uri : String,
  glb_bytes : Bytes,
) -> Unit {
  self.sources[uri] = glb_bytes
}

///|
pub impl SceneLoader for GltfSceneLoader with fn load_asset(self, source) {
  let bytes = match self.sources.get(source) {
    Some(b) => b
    None => fail("gltf asset not registered: \{source}")
  }
  let gltf = @moongltf.load_glb(bytes)
  let meshes : Array[(String, Mesh)] = []
  for i in 0..<gltf.meshes.length() {
    let mname = match gltf.meshes[i].name {
      Some(n) => n
      None => "\{source}#mesh_\{i}"
    }
    meshes.push((mname, mesh_from_gltf(gltf, i)))
  }
  let materials : Array[(String, &@material.Material)] = []
  for i in 0..<gltf.materials.length() {
    let gmat = gltf.materials[i]
    let mname = match gmat.name {
      Some(n) => n
      None => "\{source}#mat_\{i}"
    }
    let bc = gmat.pbr.base_color_factor
    let r = if bc.length() >= 1 { clamp01(bc[0]) } else { 1.0 }
    let g = if bc.length() >= 2 { clamp01(bc[1]) } else { 1.0 }
    let b = if bc.length() >= 3 { clamp01(bc[2]) } else { 1.0 }
    let a = if bc.length() >= 4 { clamp01(bc[3]) } else { 1.0 }
    let mat : &@material.Material = @material.PbrMaterial::new(
      albedo=@moonrgba.Color::srgb(r, g, b, alpha=a),
      metallic=f32(clamp01(gmat.pbr.metallic_factor)),
      roughness=f32(clamp01(gmat.pbr.roughness_factor)),
    )
    materials.push((mname, mat))
  }
  SceneAsset::new(meshes~, materials~)
}
