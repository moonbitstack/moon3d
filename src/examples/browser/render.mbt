///|
/// CPU rasteriser: vertices are shaded with the library's `Material::evaluate`
/// and the directional shadow map, colours are interpolated perspective-correct,
/// and depth is resolved per pixel.

///|
priv struct RenderReport {
  mut draws : Int32
  mut triangles : Int32
  mut culled : Int32
  mut nodes : Int32
}

///|
fn RenderReport::new() -> RenderReport {
  { draws: 0, triangles: 0, culled: 0, nodes: 0, }
}

///|
fn min_i(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_i(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn min_f(a : Float, b : Float) -> Float {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_f(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn floor_i(v : Float) -> Int32 {
  v.floor().to_int()
}

///|
/// World-space light direction (towards the light) and its colour, from the
/// first directional light of the rig.
fn light_vectors(rig : @light.LightRig) -> (@moonmath.Vec3, @moonrgba.Color) {
  let d = if rig.directional.length() > 0 {
    rig.directional[0]
  } else {
    @light.DirectionalLight::new()
  }
  let to_light = d.direction
    .neg()
    .normalize_or(@moonmath.Vec3::new(0.4F, 1.0F, 0.3F))
  (to_light, d.color)
}

///|
priv struct ShadowMap {
  size : Int32
  depth : FixedArray[Float]
  view_proj : FixedArray[Float]
}

///|
fn ShadowMap::new(size : Int32) -> ShadowMap {
  {
    size,
    depth: FixedArray::make(size * size, 1.0F),
    view_proj: FixedArray::make(16, 0.0F),
  }
}

///|
/// Render the scene depth from the key light's point of view into a square map.
fn build_shadow_map(
  sm : ShadowMap,
  scene : @scene.Scene,
  visible : Array[Int32],
  to_light : @moonmath.Vec3,
  center : @moonmath.Vec3,
) -> Unit {
  let n = sm.size
  for i in 0..<(n * n) {
    sm.depth[i] = 1.0F
  }
  let eye = center + to_light.scale(34.0F)
  let up = if to_light.y > 0.95F || to_light.y < -0.95F {
    @moonmath.Vec3::new(0.0F, 0.0F, -1.0F)
  } else {
    @moonmath.Vec3::unit_y()
  }
  let view = @moonmath.Mat4::look_at(eye, center, up)
  let proj = @moonmath.Mat4::orthographic(
    -12.0F,
    12.0F,
    -12.0F,
    12.0F,
    1.0F,
    70.0F,
  )
  let vp = proj * view
  let arr = vp.to_array()
  for i in 0..<16 {
    sm.view_proj[i] = arr[i]
  }
  let fsize = Float::from_int(n)
  for id in visible {
    let node = scene.nodes[id]
    // The ground and its inlays receive shadows; casting from them would make
    // the two coplanar surfaces occlude each other.
    let nm = node.name
    if nm == "floor" ||
      nm == "plinth" ||
      nm == "plinth-rim" ||
      nm == "plinth-ring" ||
      nm == "wb-cascade" ||
      nm == "cascade-ring" {
      continue
    }
    match node.mesh {
      Some(mesh) => {
        let model = scene.world_transform(id)
        let m = model.to_array()
        let verts = mesh.vertices
        let nv = verts.length()
        let clip : FixedArray[Float] = FixedArray::make(nv * 4, 0.0F)
        for i in 0..<nv {
          let p = verts[i].position
          let lx = m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12]
          let ly = m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13]
          let lz = m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
          let b = i * 4
          clip[b] = arr[0] * lx + arr[4] * ly + arr[8] * lz + arr[12]
          clip[b + 1] = arr[1] * lx + arr[5] * ly + arr[9] * lz + arr[13]
          clip[b + 2] = arr[2] * lx + arr[6] * ly + arr[10] * lz + arr[14]
          clip[b + 3] = arr[3] * lx + arr[7] * ly + arr[11] * lz + arr[15]
        }
        let idx = mesh.indices
        let ntris = idx.length() / 3
        for t in 0..<ntris {
          let i0 = idx[t * 3].to_int()
          let i1 = idx[t * 3 + 1].to_int()
          let i2 = idx[t * 3 + 2].to_int()
          let b0 = i0 * 4
          let b1 = i1 * 4
          let b2 = i2 * 4
          let w0 = clip[b0 + 3]
          let w1 = clip[b1 + 3]
          let w2 = clip[b2 + 3]
          if w0 <= 0.0001F || w1 <= 0.0001F || w2 <= 0.0001F {
            continue
          }
          let x0 = (clip[b0] / w0 * 0.5F + 0.5F) * fsize
          let y0 = (0.5F - clip[b0 + 1] / w0 * 0.5F) * fsize
          let z0 = clip[b0 + 2] / w0
          let x1 = (clip[b1] / w1 * 0.5F + 0.5F) * fsize
          let y1 = (0.5F - clip[b1 + 1] / w1 * 0.5F) * fsize
          let z1 = clip[b1 + 2] / w1
          let x2 = (clip[b2] / w2 * 0.5F + 0.5F) * fsize
          let y2 = (0.5F - clip[b2 + 1] / w2 * 0.5F) * fsize
          let z2 = clip[b2 + 2] / w2
          let area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
          if area > -0.01F && area < 0.01F {
            continue
          }
          let inv_area = 1.0F / area
          let xs = max_i(floor_i(min_f(min_f(x0, x1), x2)), 0)
          let xe = min_i(floor_i(max_f(max_f(x0, x1), x2)) + 1, n)
          let ys = max_i(floor_i(min_f(min_f(y0, y1), y2)), 0)
          let ye = min_i(floor_i(max_f(max_f(y0, y1), y2)) + 1, n)
          for py in ys..<ye {
            let fy = Float::from_int(py) + 0.5F
            let dy0 = fy - y0
            let dy1 = fy - y1
            let dy2 = fy - y2
            for px in xs..<xe {
              let fx = Float::from_int(px) + 0.5F
              let l2 = ((x1 - x0) * dy0 - (y1 - y0) * (fx - x0)) * inv_area
              let l0 = ((x2 - x1) * dy1 - (y2 - y1) * (fx - x1)) * inv_area
              let l1 = ((x0 - x2) * dy2 - (y0 - y2) * (fx - x2)) * inv_area
              if l0 < 0.0F || l1 < 0.0F || l2 < 0.0F {
                continue
              }
              let z = l0 * z0 + l1 * z1 + l2 * z2
              let di = py * n + px
              if z < sm.depth[di] {
                sm.depth[di] = z
              }
            }
          }
        }
      }
      None => ()
    }
  }
}

///|
/// Shadow lookup at a world point. Returns 1 when lit, 0 when shadowed.
fn sample_shadow(sm : ShadowMap, wx : Float, wy : Float, wz : Float) -> Float {
  let n = sm.size
  let m = sm.view_proj
  let x = m[0] * wx + m[4] * wy + m[8] * wz + m[12]
  let y = m[1] * wx + m[5] * wy + m[9] * wz + m[13]
  let z = m[2] * wx + m[6] * wy + m[10] * wz + m[14]
  let w = m[3] * wx + m[7] * wy + m[11] * wz + m[15]
  if w <= 0.0001F {
    return 1.0F
  }
  let fn_size = Float::from_int(n)
  let u = (x / w * 0.5F + 0.5F) * fn_size
  let v = (0.5F - y / w * 0.5F) * fn_size
  let d = z / w - 0.0045F
  if u < 0.0F || v < 0.0F || u >= fn_size - 1.0F || v >= fn_size - 1.0F {
    return 1.0F
  }
  let iu = u.to_int()
  let iv = v.to_int()
  if d <= sm.depth[iv * n + iu] {
    1.0F
  } else {
    0.0F
  }
}

///|
priv struct Shade {
  to_light : @moonmath.Vec3
  light_col : @moonrgba.Color
  cam_x : Float
  cam_y : Float
  cam_z : Float
  amb_r : Float
  amb_g : Float
  amb_b : Float
  amb_scale : Float
  gain : Float
  fog_r : Float
  fog_g : Float
  fog_b : Float
  fog_start : Float
  fog_inv : Float
}

///|
fn shade_vertex(
  ctx : Shade,
  mat : &@material.Material,
  wx : Float,
  wy : Float,
  wz : Float,
  nx : Float,
  ny : Float,
  nz : Float,
  base_r : Float,
  base_g : Float,
  base_b : Float,
  out : FixedArray[Float],
  at : Int32,
) -> Unit {
  let nlen = (nx * nx + ny * ny + nz * nz).sqrt()
  let inv_n = if nlen > 0.00001F { 1.0F / nlen } else { 1.0F }
  let normal = @moonmath.Vec3::new(nx * inv_n, ny * inv_n, nz * inv_n)
  let vx = ctx.cam_x - wx
  let vy = ctx.cam_y - wy
  let vz = ctx.cam_z - wz
  let vlen = (vx * vx + vy * vy + vz * vz).sqrt()
  let inv_v = if vlen > 0.00001F { 1.0F / vlen } else { 1.0F }
  let view = @moonmath.Vec3::new(vx * inv_v, vy * inv_v, vz * inv_v)
  let shaded = mat.evaluate(normal, view, ctx.to_light, ctx.light_col)
  let (sr, sg, sb) = shaded.rgb8()
  let direct = ctx.gain
  let mut rr = Float::from_int(sr) * direct +
    base_r * (ctx.amb_r / 255.0F) * ctx.amb_scale
  let mut gg = Float::from_int(sg) * direct +
    base_g * (ctx.amb_g / 255.0F) * ctx.amb_scale
  let mut bb = Float::from_int(sb) * direct +
    base_b * (ctx.amb_b / 255.0F) * ctx.amb_scale
  if vlen > ctx.fog_start {
    let ft = clamp_f((vlen - ctx.fog_start) * ctx.fog_inv, 0.0F, 0.78F)
    rr = rr + (ctx.fog_r - rr) * ft
    gg = gg + (ctx.fog_g - gg) * ft
    bb = bb + (ctx.fog_b - bb) * ft
  }
  let b = at * 3
  out[b] = clamp_f(rr, 0.0F, 255.0F)
  out[b + 1] = clamp_f(gg, 0.0F, 255.0F)
  out[b + 2] = clamp_f(bb, 0.0F, 255.0F)
}

///|
/// Render one studio frame. `report` receives draw, triangle and cull counts.
fn render_scene(
  fb : FrameBuffer,
  shadow : ShadowMap,
  scene : @scene.Scene,
  cam : @camera.Camera,
  rig : @light.LightRig,
  dark : Bool,
  rebuild_shadow : Bool,
  report : RenderReport,
) -> Unit {
  let pal = palette(dark)
  clear_backdrop(fb, pal)
  let w = fb.width
  let h = fb.height
  let fw = Float::from_int(w)
  let fh = Float::from_int(h)
  let vp = cam.view_projection()
  let v = vp.to_array()
  let visible = match cam.frustum() {
    Some(f) => scene.visible_nodes(f)
    None => []
  }
  let (to_light, light_rgb) = light_vectors(rig)
  let (ar, ag, ab) = rig.ambient.color.rgb8()
  let amb_scale = rig.ambient.intensity * (if dark { 0.95F } else { 0.9F })
  let raw_gain = clamp_f(
    if rig.directional.length() > 0 {
      rig.directional[0].intensity / 1.15F
    } else {
      1.0F
    },
    0.2F,
    2.2F,
  )
  let gain = if dark { raw_gain } else { raw_gain * 0.72F }
  report.draws = 0
  report.triangles = 0
  report.nodes = scene.nodes.length()
  let mut mesh_nodes = 0
  for n in scene.nodes {
    if n.visible && n.mesh is Some(_) {
      mesh_nodes = mesh_nodes + 1
    }
  }
  report.culled = if mesh_nodes > visible.length() {
    mesh_nodes - visible.length()
  } else {
    0
  }
  if rebuild_shadow {
    build_shadow_map(shadow, scene, visible, to_light, cam.target)
  }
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
        // clip-space x, y, z, w per vertex
        let clip : FixedArray[Float] = FixedArray::make(nverts * 4, 0.0F)
        // world position per vertex for the per-pixel shadow lookup
        let wpos : FixedArray[Float] = FixedArray::make(nverts * 3, 0.0F)
        // shaded rgb per vertex
        let cols : FixedArray[Float] = FixedArray::make(nverts * 3, 0.0F)
        for i in 0..<nverts {
          let vt = verts[i]
          let p = vt.position
          let wx = m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12]
          let wy = m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13]
          let wz = m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
          wpos[i * 3] = wx
          wpos[i * 3 + 1] = wy
          wpos[i * 3 + 2] = wz
          let b = i * 4
          clip[b] = v[0] * wx + v[4] * wy + v[8] * wz + v[12]
          clip[b + 1] = v[1] * wx + v[5] * wy + v[9] * wz + v[13]
          clip[b + 2] = v[2] * wx + v[6] * wy + v[10] * wz + v[14]
          clip[b + 3] = v[3] * wx + v[7] * wy + v[11] * wz + v[15]
          let n = vt.normal
          let nx = m[0] * n.x + m[4] * n.y + m[8] * n.z
          let ny = m[1] * n.x + m[5] * n.y + m[9] * n.z
          let nz = m[2] * n.x + m[6] * n.y + m[10] * n.z
          shade_vertex(
            ctx, mat, wx, wy, wz, nx, ny, nz, base_r, base_g, base_b, cols, i,
          )
        }
        let idx = mesh.indices
        let ntris = idx.length() / 3
        let mut drawn_tris = 0
        for t in 0..<ntris {
          let i0 = idx[t * 3].to_int()
          let i1 = idx[t * 3 + 1].to_int()
          let i2 = idx[t * 3 + 2].to_int()
          let b0 = i0 * 4
          let b1 = i1 * 4
          let b2 = i2 * 4
          let w0 = clip[b0 + 3]
          let w1 = clip[b1 + 3]
          let w2 = clip[b2 + 3]
          if w0 <= 0.001F || w1 <= 0.001F || w2 <= 0.001F {
            continue
          }
          let inv_w0 = 1.0F / w0
          let inv_w1 = 1.0F / w1
          let inv_w2 = 1.0F / w2
          let x0 = (clip[b0] * inv_w0 * 0.5F + 0.5F) * fw
          let y0 = (0.5F - clip[b0 + 1] * inv_w0 * 0.5F) * fh
          let z0 = clip[b0 + 2] * inv_w0
          let x1 = (clip[b1] * inv_w1 * 0.5F + 0.5F) * fw
          let y1 = (0.5F - clip[b1 + 1] * inv_w1 * 0.5F) * fh
          let z1 = clip[b1 + 2] * inv_w1
          let x2 = (clip[b2] * inv_w2 * 0.5F + 0.5F) * fw
          let y2 = (0.5F - clip[b2 + 1] * inv_w2 * 0.5F) * fh
          let z2 = clip[b2 + 2] * inv_w2
          let area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
          if area > -0.01F && area < 0.01F {
            continue
          }
          let x_start = max_i(floor_i(min_f(min_f(x0, x1), x2)), 0)
          let x_end = min_i(floor_i(max_f(max_f(x0, x1), x2)) + 1, w)
          let y_start = max_i(floor_i(min_f(min_f(y0, y1), y2)), 0)
          let y_end = min_i(floor_i(max_f(max_f(y0, y1), y2)) + 1, h)
          if x_start >= x_end || y_start >= y_end {
            continue
          }
          let inv_area = 1.0F / area
          let c0r = cols[i0 * 3]
          let c0g = cols[i0 * 3 + 1]
          let c0b = cols[i0 * 3 + 2]
          let c1r = cols[i1 * 3]
          let c1g = cols[i1 * 3 + 1]
          let c1b = cols[i1 * 3 + 2]
          let c2r = cols[i2 * 3]
          let c2g = cols[i2 * 3 + 1]
          let c2b = cols[i2 * 3 + 2]
          let w0x = wpos[i0 * 3]
          let w0y = wpos[i0 * 3 + 1]
          let w0z = wpos[i0 * 3 + 2]
          let w1x = wpos[i1 * 3]
          let w1y = wpos[i1 * 3 + 1]
          let w1z = wpos[i1 * 3 + 2]
          let w2x = wpos[i2 * 3]
          let w2y = wpos[i2 * 3 + 1]
          let w2z = wpos[i2 * 3 + 2]
          for py in y_start..<y_end {
            let fy = Float::from_int(py) + 0.5F
            let dy0 = fy - y0
            let dy1 = fy - y1
            let dy2 = fy - y2
            let row = py * w
            for px in x_start..<x_end {
              let fx = Float::from_int(px) + 0.5F
              let l2 = ((x1 - x0) * dy0 - (y1 - y0) * (fx - x0)) * inv_area
              let l0 = ((x2 - x1) * dy1 - (y2 - y1) * (fx - x1)) * inv_area
              let l1 = ((x0 - x2) * dy2 - (y0 - y2) * (fx - x2)) * inv_area
              if l0 < 0.0F || l1 < 0.0F || l2 < 0.0F {
                continue
              }
              let z = l0 * z0 + l1 * z1 + l2 * z2
              let di = row + px
              if z < fb.depth[di] {
                fb.depth[di] = z
                let g0 = l0 * inv_w0
                let g1 = l1 * inv_w1
                let g2 = l2 * inv_w2
                let inv_iw = 1.0F / (g0 + g1 + g2)
                let a0 = g0 * inv_iw
                let a1 = g1 * inv_iw
                let a2 = g2 * inv_iw
                let lit = sample_shadow(
                  shadow,
                  w0x * a0 + w1x * a1 + w2x * a2,
                  w0y * a0 + w1y * a1 + w2y * a2,
                  w0z * a0 + w1z * a1 + w2z * a2,
                )
                let shade_k = 0.2F + 0.8F * lit
                let cr = (c0r * a0 + c1r * a1 + c2r * a2) * shade_k
                let cg = (c0g * a0 + c1g * a1 + c2g * a2) * shade_k
                let cb = (c0b * a0 + c1b * a1 + c2b * a2) * shade_k
                let ci = di * 4
                fb.color[ci] = clamp_f(cr + 0.5F, 0.0F, 255.0F)
                  .to_int()
                  .to_byte()
                fb.color[ci + 1] = clamp_f(cg + 0.5F, 0.0F, 255.0F)
                  .to_int()
                  .to_byte()
                fb.color[ci + 2] = clamp_f(cb + 0.5F, 0.0F, 255.0F)
                  .to_int()
                  .to_byte()
                fb.color[ci + 3] = b'\xff'
              }
            }
          }
          drawn_tris = drawn_tris + 1
        }
        report.draws = report.draws + 1
        report.triangles = report.triangles + drawn_tris
      }
      None => ()
    }
  }
}
