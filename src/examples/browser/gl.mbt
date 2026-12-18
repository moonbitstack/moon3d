///|
/// GPU presentation export: the same visible set, world transforms,
/// `Material::evaluate` shading, light rig and cascaded shadow map the CPU
/// rasteriser uses are packed as a flat triangle list (world position plus
/// pre-shaded colour) for the page's WebGL2 stage. The browser blitter only
/// rasterises, tests shadows and runs the post passes on the GPU.

///|
/// Advances one frame and returns the flattened vertex list: nine floats
/// `(x, y, z, r, g, b, nx, ny, nz)` per triangle corner, colours in 0..255 and
/// the world normal for the GPU shadow lookup's normal offset.
#export_name("m3d_gl_frame")
pub fn m3d_gl_frame(dt_ms : Int32) -> Array[Float] {
  let store = st()
  advance(store, dt_ms)
  let scene = store.scene
  let cam = current_camera(store)
  let rig = current_rig(store)
  let visible = match cam.frustum() {
    Some(f) => scene.visible_nodes(f)
    None => []
  }
  let (to_light, light_rgb) = light_vectors(rig)
  let rebuild_shadow = store.shadow_dirty || store.travel < 1.0F
  store.shadow_dirty = false
  if rebuild_shadow {
    build_shadow_map(store.shadow, scene, visible, to_light, cam.target)
    store.gl_shadow_epoch = store.gl_shadow_epoch + 1
  }
  let report = store.report
  report.draws = 0
  report.triangles = 0
  report.nodes = scene.nodes.length()
  let mut mesh_nodes = 0
  let mut tri_total = 0
  for n in scene.nodes {
    if n.visible && n.mesh is Some(_) {
      mesh_nodes = mesh_nodes + 1
    }
  }
  for id in visible {
    let node = scene.nodes[id]
    match node.mesh {
      Some(mesh) => tri_total = tri_total + mesh.indices.length() / 3
      None => ()
    }
  }
  report.culled = if mesh_nodes > visible.length() {
    mesh_nodes - visible.length()
  } else {
    0
  }
  let out : Array[Float] = Array(capacity=tri_total * 27)
  let pal = palette(store.dark)
  let (ar, ag, ab) = rig.ambient.color.rgb8()
  let amb_scale = rig.ambient.intensity *
    (if store.dark { 0.95F } else { 0.9F })
  let raw_gain = clamp_f(
    if rig.directional.length() > 0 {
      rig.directional[0].intensity / 1.15F
    } else {
      1.0F
    },
    0.2F,
    2.2F,
  )
  let gain = if store.dark { raw_gain } else { raw_gain * 0.72F }
  let (fr, fg, fb_c) = pal.fog
  let ctx : Shade = {
    to_light,
    light_col: light_rgb,
    cam_x: cam.position.x,
    cam_y: cam.position.y,
    cam_z: cam.position.z,
    amb_r: Float::from_int(ar),
    amb_g: Float::from_int(ag),
    amb_b: Float::from_int(ab),
    amb_scale,
    gain,
    fog_r: Float::from_int(fr),
    fog_g: Float::from_int(fg),
    fog_b: Float::from_int(fb_c),
    fog_start: 16.0F,
    fog_inv: 1.0F / 34.0F,
  }
  let mut emitted_tris = 0
  for id in visible {
    let node = scene.nodes[id]
    match node.mesh {
      Some(mesh) => {
        let mat = match scene.materials.get(node.material_name) {
          Some(m) => m
          None => continue
        }
        let base = mat.base_color()
        let (br, bg, bb) = base.rgb8()
        let base_r = Float::from_int(br)
        let base_g = Float::from_int(bg)
        let base_b = Float::from_int(bb)
        let model = scene.world_transform(id)
        let m = model.to_array()
        let verts = mesh.vertices
        let nverts = verts.length()
        store.fb.ensure_vertices(nverts)
        let cols = store.fb.vcol
        let wpos = store.fb.vclip
        let wnrm = store.fb.vnorm
        for i in 0..<nverts {
          let vt = verts[i]
          let p = vt.position
          let wx = m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12]
          let wy = m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13]
          let wz = m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
          wpos.unsafe_set(i * 3, wx)
          wpos.unsafe_set(i * 3 + 1, wy)
          wpos.unsafe_set(i * 3 + 2, wz)
          let n = vt.normal
          let nx = m[0] * n.x + m[4] * n.y + m[8] * n.z
          let ny = m[1] * n.x + m[5] * n.y + m[9] * n.z
          let nz = m[2] * n.x + m[6] * n.y + m[10] * n.z
          wnrm.unsafe_set(i * 3, nx)
          wnrm.unsafe_set(i * 3 + 1, ny)
          wnrm.unsafe_set(i * 3 + 2, nz)
          shade_vertex(
            ctx,
            mat,
            wx,
            wy,
            wz,
            nx,
            ny,
            nz,
            base_r,
            base_g,
            base_b,
            cols,
            i,
            apply_fog=false,
          )
        }
        let idx = mesh.indices
        let ntris = idx.length() / 3
        for t in 0..<ntris {
          let i0 = idx[t * 3].to_int()
          let i1 = idx[t * 3 + 1].to_int()
          let i2 = idx[t * 3 + 2].to_int()
          for j in [i0, i1, i2] {
            out.push(wpos.unsafe_get(j * 3))
            out.push(wpos.unsafe_get(j * 3 + 1))
            out.push(wpos.unsafe_get(j * 3 + 2))
            out.push(cols.unsafe_get(j * 3))
            out.push(cols.unsafe_get(j * 3 + 1))
            out.push(cols.unsafe_get(j * 3 + 2))
            out.push(wnrm.unsafe_get(j * 3))
            out.push(wnrm.unsafe_get(j * 3 + 1))
            out.push(wnrm.unsafe_get(j * 3 + 2))
          }
        }
        emitted_tris = emitted_tris + ntris
        report.draws = report.draws + 1
      }
      None => ()
    }
  }
  report.triangles = emitted_tris
  store.gl_tri_count = emitted_tris
  out
}

///|
/// Triangle count emitted by the last `m3d_gl_frame`.
#export_name("m3d_gl_tri_count")
pub fn m3d_gl_tri_count() -> Int32 {
  st().gl_tri_count
}

///|
/// Current camera view-projection matrix, 16 column-major floats.
#export_name("m3d_gl_view_proj")
pub fn m3d_gl_view_proj() -> FixedArray[Float] {
  current_camera(st()).view_projection().to_array()
}

///|
/// Current camera position, three floats, for fragment-space distance fog.
#export_name("m3d_gl_camera_pos")
pub fn m3d_gl_camera_pos() -> FixedArray[Float] {
  let p = current_camera(st()).position
  let out = FixedArray::make(3, 0.0F)
  out.unsafe_set(0, p.x)
  out.unsafe_set(1, p.y)
  out.unsafe_set(2, p.z)
  out
}

///|
/// Current shadow view-projection matrix, 16 column-major floats.
#export_name("m3d_gl_shadow_matrix")
pub fn m3d_gl_shadow_matrix() -> FixedArray[Float] {
  st().shadow.view_proj
}

///|
/// Shadow depth map, row-major square of `m3d_gl_shadow_size` floats.
#export_name("m3d_gl_shadow_depth")
pub fn m3d_gl_shadow_depth() -> FixedArray[Float] {
  st().shadow.depth
}

///|
/// Counter bumped whenever the shadow map is rebuilt, so the GPU stage only
/// re-uploads the depth texture when it actually changed.
#export_name("m3d_gl_shadow_epoch")
pub fn m3d_gl_shadow_epoch() -> Int32 {
  st().gl_shadow_epoch
}

///|
/// Side length of the square shadow map.
#export_name("m3d_gl_shadow_size")
pub fn m3d_gl_shadow_size() -> Int32 {
  st().shadow.size
}

///|
/// Studio backdrop palette: top, horizon, bottom and fog RGB, in 0..255.
#export_name("m3d_gl_palette")
pub fn m3d_gl_palette() -> FixedArray[Float] {
  let pal = palette(st().dark)
  let out = FixedArray::make(12, 0.0F)
  let colors = [pal.top, pal.horizon, pal.bottom, pal.fog]
  for i in 0..<4 {
    let c = colors[i]
    out.unsafe_set(i * 3, Float::from_int(c.0))
    out.unsafe_set(i * 3 + 1, Float::from_int(c.1))
    out.unsafe_set(i * 3 + 2, Float::from_int(c.2))
  }
  out
}
