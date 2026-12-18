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
  let depth = sm.depth
  for i in 0..<(n * n) {
    depth.unsafe_set(i, 1.0F)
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
          clip.unsafe_set(b, arr[0] * lx + arr[4] * ly + arr[8] * lz + arr[12])
          clip.unsafe_set(
            b + 1,
            arr[1] * lx + arr[5] * ly + arr[9] * lz + arr[13],
          )
          clip.unsafe_set(
            b + 2,
            arr[2] * lx + arr[6] * ly + arr[10] * lz + arr[14],
          )
          clip.unsafe_set(
            b + 3,
            arr[3] * lx + arr[7] * ly + arr[11] * lz + arr[15],
          )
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
          let w0 = clip.unsafe_get(b0 + 3)
          let w1 = clip.unsafe_get(b1 + 3)
          let w2 = clip.unsafe_get(b2 + 3)
          if w0 <= 0.0001F || w1 <= 0.0001F || w2 <= 0.0001F {
            continue
          }
          let x0 = (clip.unsafe_get(b0) / w0 * 0.5F + 0.5F) * fsize
          let y0 = (0.5F - clip.unsafe_get(b0 + 1) / w0 * 0.5F) * fsize
          let z0 = clip.unsafe_get(b0 + 2) / w0
          let x1 = (clip.unsafe_get(b1) / w1 * 0.5F + 0.5F) * fsize
          let y1 = (0.5F - clip.unsafe_get(b1 + 1) / w1 * 0.5F) * fsize
          let z1 = clip.unsafe_get(b1 + 2) / w1
          let x2 = (clip.unsafe_get(b2) / w2 * 0.5F + 0.5F) * fsize
          let y2 = (0.5F - clip.unsafe_get(b2 + 1) / w2 * 0.5F) * fsize
          let z2 = clip.unsafe_get(b2 + 2) / w2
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
              if z < depth.unsafe_get(di) {
                depth.unsafe_set(di, z)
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
  apply_fog~ : Bool = true,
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
  if apply_fog && vlen > ctx.fog_start {
    let ft = clamp_f((vlen - ctx.fog_start) * ctx.fog_inv, 0.0F, 0.78F)
    rr = rr + (ctx.fog_r - rr) * ft
    gg = gg + (ctx.fog_g - gg) * ft
    bb = bb + (ctx.fog_b - bb) * ft
  }
  let b = at * 3
  out.unsafe_set(b, clamp_f(rr, 0.0F, 255.0F))
  out.unsafe_set(b + 1, clamp_f(gg, 0.0F, 255.0F))
  out.unsafe_set(b + 2, clamp_f(bb, 0.0F, 255.0F))
}

///|
/// Render one studio frame. `report` receives draw, triangle and cull counts.
///
/// Every interpolant that a pixel needs (three barycentrics, depth, the
/// perspective denominator, three colour numerators and the four shadow-clip
/// numerators) is affine in screen space, so each is reduced to one
/// `value += step` add per pixel instead of being re-evaluated from scratch.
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
  let smv = shadow.view_proj
  let sm0 = smv[0]
  let sm1 = smv[1]
  let sm2 = smv[2]
  let sm3 = smv[3]
  let sm4 = smv[4]
  let sm5 = smv[5]
  let sm6 = smv[6]
  let sm7 = smv[7]
  let sm8 = smv[8]
  let sm9 = smv[9]
  let sm10 = smv[10]
  let sm11 = smv[11]
  let sm12 = smv[12]
  let sm13 = smv[13]
  let sm14 = smv[14]
  let sm15 = smv[15]
  let sn = shadow.size
  let sn_f = Float::from_int(sn)
  let sdepth = shadow.depth
  let color = fb.color
  let depth = fb.depth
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
        fb.ensure_vertices(nverts)
        let clip = fb.vclip
        let cols = fb.vcol
        let sclip = fb.vscl
        for i in 0..<nverts {
          let vt = verts[i]
          let p = vt.position
          let wx = m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12]
          let wy = m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13]
          let wz = m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
          let b = i * 4
          clip.unsafe_set(b, v[0] * wx + v[4] * wy + v[8] * wz + v[12])
          clip.unsafe_set(b + 1, v[1] * wx + v[5] * wy + v[9] * wz + v[13])
          clip.unsafe_set(b + 2, v[2] * wx + v[6] * wy + v[10] * wz + v[14])
          clip.unsafe_set(b + 3, v[3] * wx + v[7] * wy + v[11] * wz + v[15])
          sclip.unsafe_set(b, sm0 * wx + sm4 * wy + sm8 * wz + sm12)
          sclip.unsafe_set(b + 1, sm1 * wx + sm5 * wy + sm9 * wz + sm13)
          sclip.unsafe_set(b + 2, sm2 * wx + sm6 * wy + sm10 * wz + sm14)
          sclip.unsafe_set(b + 3, sm3 * wx + sm7 * wy + sm11 * wz + sm15)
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
          let w0 = clip.unsafe_get(b0 + 3)
          let w1 = clip.unsafe_get(b1 + 3)
          let w2 = clip.unsafe_get(b2 + 3)
          if w0 <= 0.001F || w1 <= 0.001F || w2 <= 0.001F {
            continue
          }
          let iw0 = 1.0F / w0
          let iw1 = 1.0F / w1
          let iw2 = 1.0F / w2
          let x0 = (clip.unsafe_get(b0) * iw0 * 0.5F + 0.5F) * fw
          let y0 = (0.5F - clip.unsafe_get(b0 + 1) * iw0 * 0.5F) * fh
          let z0 = clip.unsafe_get(b0 + 2) * iw0
          let x1 = (clip.unsafe_get(b1) * iw1 * 0.5F + 0.5F) * fw
          let y1 = (0.5F - clip.unsafe_get(b1 + 1) * iw1 * 0.5F) * fh
          let z1 = clip.unsafe_get(b1 + 2) * iw1
          let x2 = (clip.unsafe_get(b2) * iw2 * 0.5F + 0.5F) * fw
          let y2 = (0.5F - clip.unsafe_get(b2 + 1) * iw2 * 0.5F) * fh
          let z2 = clip.unsafe_get(b2 + 2) * iw2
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
          // Barycentric planes: l_i(x, y) = A_i * x + B_i * y + C_i.
          let l0a = -(y2 - y1) * inv_area
          let l0b = (x2 - x1) * inv_area
          let l0c = ((y2 - y1) * x1 - (x2 - x1) * y1) * inv_area
          let l1a = -(y0 - y2) * inv_area
          let l1b = (x0 - x2) * inv_area
          let l1c = ((y0 - y2) * x2 - (x0 - x2) * y2) * inv_area
          let l2a = -(y1 - y0) * inv_area
          let l2b = (x1 - x0) * inv_area
          let l2c = ((y1 - y0) * x0 - (x1 - x0) * y0) * inv_area
          // Depth, perspective denominator and colour numerators.
          let za = l0a * z0 + l1a * z1 + l2a * z2
          let zb = l0b * z0 + l1b * z1 + l2b * z2
          let zc = l0c * z0 + l1c * z1 + l2c * z2
          let ga = l0a * iw0 + l1a * iw1 + l2a * iw2
          let gb = l0b * iw0 + l1b * iw1 + l2b * iw2
          let gc = l0c * iw0 + l1c * iw1 + l2c * iw2
          let c0r = cols.unsafe_get(i0 * 3) * iw0
          let c0g = cols.unsafe_get(i0 * 3 + 1) * iw0
          let c0b = cols.unsafe_get(i0 * 3 + 2) * iw0
          let c1r = cols.unsafe_get(i1 * 3) * iw1
          let c1g = cols.unsafe_get(i1 * 3 + 1) * iw1
          let c1b = cols.unsafe_get(i1 * 3 + 2) * iw1
          let c2r = cols.unsafe_get(i2 * 3) * iw2
          let c2g = cols.unsafe_get(i2 * 3 + 1) * iw2
          let c2b = cols.unsafe_get(i2 * 3 + 2) * iw2
          let ra = l0a * c0r + l1a * c1r + l2a * c2r
          let rb = l0b * c0r + l1b * c1r + l2b * c2r
          let rc = l0c * c0r + l1c * c1r + l2c * c2r
          let gca = l0a * c0g + l1a * c1g + l2a * c2g
          let gcb = l0b * c0g + l1b * c1g + l2b * c2g
          let gcc = l0c * c0g + l1c * c1g + l2c * c2g
          let ba = l0a * c0b + l1a * c1b + l2a * c2b
          let bb2 = l0b * c0b + l1b * c1b + l2b * c2b
          let bc = l0c * c0b + l1c * c1b + l2c * c2b
          // Shadow-clip numerators: S = sum(l_i * shadow_clip(vertex_i) / w_i).
          let s0x = sclip.unsafe_get(b0) * iw0
          let s0y = sclip.unsafe_get(b0 + 1) * iw0
          let s0z = sclip.unsafe_get(b0 + 2) * iw0
          let s0w = sclip.unsafe_get(b0 + 3) * iw0
          let s1x = sclip.unsafe_get(b1) * iw1
          let s1y = sclip.unsafe_get(b1 + 1) * iw1
          let s1z = sclip.unsafe_get(b1 + 2) * iw1
          let s1w = sclip.unsafe_get(b1 + 3) * iw1
          let s2x = sclip.unsafe_get(b2) * iw2
          let s2y = sclip.unsafe_get(b2 + 1) * iw2
          let s2z = sclip.unsafe_get(b2 + 2) * iw2
          let s2w = sclip.unsafe_get(b2 + 3) * iw2
          let sxa = l0a * s0x + l1a * s1x + l2a * s2x
          let sxb = l0b * s0x + l1b * s1x + l2b * s2x
          let sxc = l0c * s0x + l1c * s1x + l2c * s2x
          let sya = l0a * s0y + l1a * s1y + l2a * s2y
          let syb = l0b * s0y + l1b * s1y + l2b * s2y
          let syc = l0c * s0y + l1c * s1y + l2c * s2y
          let sza = l0a * s0z + l1a * s1z + l2a * s2z
          let szb = l0b * s0z + l1b * s1z + l2b * s2z
          let szc = l0c * s0z + l1c * s1z + l2c * s2z
          let swa = l0a * s0w + l1a * s1w + l2a * s2w
          let swb = l0b * s0w + l1b * s1w + l2b * s2w
          let swc = l0c * s0w + l1c * s1w + l2c * s2w
          let fx0 = Float::from_int(x_start) + 0.5F
          let fy0 = Float::from_int(y_start) + 0.5F
          let mut l0_row = l0a * fx0 + l0b * fy0 + l0c
          let mut l1_row = l1a * fx0 + l1b * fy0 + l1c
          let mut l2_row = l2a * fx0 + l2b * fy0 + l2c
          let mut z_row = za * fx0 + zb * fy0 + zc
          let mut g_row = ga * fx0 + gb * fy0 + gc
          let mut r_row = ra * fx0 + rb * fy0 + rc
          let mut gc_row = gca * fx0 + gcb * fy0 + gcc
          let mut b_row = ba * fx0 + bb2 * fy0 + bc
          let mut sx_row = sxa * fx0 + sxb * fy0 + sxc
          let mut sy_row = sya * fx0 + syb * fy0 + syc
          let mut sz_row = sza * fx0 + szb * fy0 + szc
          let mut sw_row = swa * fx0 + swb * fy0 + swc
          let span = x_end - x_start
          for py in y_start..<y_end {
            let row = py * w
            let mut l0 = l0_row
            let mut l1 = l1_row
            let mut l2 = l2_row
            let mut z = z_row
            let mut g = g_row
            let mut rn = r_row
            let mut gn = gc_row
            let mut bn = b_row
            let mut sx = sx_row
            let mut sy = sy_row
            let mut sz = sz_row
            let mut sw = sw_row
            for k in 0..<span {
              if l0 >= 0.0F && l1 >= 0.0F && l2 >= 0.0F {
                let di = row + x_start + k
                if z < depth.unsafe_get(di) {
                  depth.unsafe_set(di, z)
                  let inv_g = 1.0F / g
                  let inv_sw = 1.0F / sw
                  let u = (sx * inv_sw * 0.5F + 0.5F) * sn_f
                  let v = (0.5F - sy * inv_sw * 0.5F) * sn_f
                  let d = sz * inv_sw - 0.0045F
                  let mut lit = 1.0F
                  if sw > 0.0001F &&
                    u >= 0.0F &&
                    v >= 0.0F &&
                    u < sn_f - 1.0F &&
                    v < sn_f - 1.0F {
                    let iu = u.to_int()
                    let iv = v.to_int()
                    if d > sdepth.unsafe_get(iv * sn + iu) {
                      lit = 0.0F
                    }
                  }
                  let shade = (0.2F + 0.8F * lit) * inv_g
                  let mut rr = rn * shade + 0.5F
                  let mut rg = gn * shade + 0.5F
                  let mut rbl = bn * shade + 0.5F
                  if rr > 255.0F {
                    rr = 255.0F
                  } else if rr < 0.0F {
                    rr = 0.0F
                  }
                  if rg > 255.0F {
                    rg = 255.0F
                  } else if rg < 0.0F {
                    rg = 0.0F
                  }
                  if rbl > 255.0F {
                    rbl = 255.0F
                  } else if rbl < 0.0F {
                    rbl = 0.0F
                  }
                  let ci = di * 4
                  color.unsafe_set(ci, rr.to_int().to_byte())
                  color.unsafe_set(ci + 1, rg.to_int().to_byte())
                  color.unsafe_set(ci + 2, rbl.to_int().to_byte())
                  color.unsafe_set(ci + 3, b'\xff')
                }
              }
              l0 = l0 + l0a
              l1 = l1 + l1a
              l2 = l2 + l2a
              z = z + za
              g = g + ga
              rn = rn + ra
              gn = gn + gca
              bn = bn + ba
              sx = sx + sxa
              sy = sy + sya
              sz = sz + sza
              sw = sw + swa
            }
            l0_row = l0_row + l0b
            l1_row = l1_row + l1b
            l2_row = l2_row + l2b
            z_row = z_row + zb
            g_row = g_row + gb
            r_row = r_row + rb
            gc_row = gc_row + gcb
            b_row = b_row + bb2
            sx_row = sx_row + sxb
            sy_row = sy_row + syb
            sz_row = sz_row + szb
            sw_row = sw_row + swb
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
