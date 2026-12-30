// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
