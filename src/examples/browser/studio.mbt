///|
/// Studio state: the orbiting camera, the live material and light settings, the
/// station travel animation, and the exported functions the pages call.

///|
priv struct Studio {
  mut dark : Bool
  mut motion : Bool
  mut mode : Int32
  mut station : Int32
  mut travel : Float
  mut from_tx : Float
  mut from_ty : Float
  mut from_tz : Float
  mut from_yaw : Float
  mut from_pitch : Float
  mut from_dist : Float
  mut time : Float
  mut idle : Float
  mut dirty : Bool
  mut shadow_dirty : Bool
  mut picked : String
  mut gl_tri_count : Int32
  mut gl_shadow_epoch : Int32
  mut view_w : Int32
  mut view_h : Int32
  mut mat_mode : Int32
  mut metallic : Float
  mut roughness : Float
  mut bands : Int32
  mut rim : Float
  mut cascade_count : Int32
  mut cascade_lambda : Float
  mut light_intensity : Float
  mut scene : @scene.Scene
  mut spinners : Array[Spinner]
  orbit : @camera.OrbitController
  fb : FrameBuffer
  shadow : ShadowMap
  report : RenderReport
  post : PostConfig
}

///|
fn Studio::new() -> Studio {
  let orbit = @camera.OrbitController::new(
    target=@moonmath.Vec3::new(-2.4F, 2.15F, -1.1F),
    distance=10.8F,
    yaw=0.58F,
    pitch=0.16F,
    min_distance=4.5F,
    max_distance=22.0F,
  )
  {
    dark: true,
    motion: true,
    mode: 0,
    station: 0,
    travel: 1.0F,
    from_tx: -2.4F,
    from_ty: 2.15F,
    from_tz: -1.1F,
    from_yaw: 0.58F,
    from_pitch: 0.16F,
    from_dist: 10.8F,
    time: 0.0F,
    idle: 0.0F,
    dirty: true,
    shadow_dirty: true,
    picked: "",
    gl_tri_count: 0,
    gl_shadow_epoch: 0,
    view_w: 360,
    view_h: 203,
    mat_mode: 0,
    metallic: 0.4F,
    roughness: 0.22F,
    bands: 3,
    rim: 2.6F,
    cascade_count: 4,
    cascade_lambda: 0.72F,
    light_intensity: 1.15F,
    scene: @scene.Scene::new(),
    spinners: [],
    orbit,
    fb: FrameBuffer::new(360, 203),
    shadow: ShadowMap::new(512),
    report: RenderReport::new(),
    post: PostConfig::new(),
  }
}

///|
let studio_state : Array[Studio] = [Studio::new()]

///|
fn st() -> Studio {
  studio_state[0]
}

///|
fn smooth(t : Float) -> Float {
  let c = clamp_f(t, 0.0F, 1.0F)
  c * c * (3.0F - 2.0F * c)
}

///|
/// Target, yaw, pitch and distance for the active mode and station.
fn station_spec(store : Studio) -> (Float, Float, Float, Float, Float, Float) {
  match store.mode {
    0 =>
      match store.station {
        1 => (-2.6F, 2.2F, -26.0F, 0.72F, 0.2F, 12.0F)
        2 => (2.9F, 1.8F, -50.4F, 0.28F, 0.12F, 11.2F)
        3 => (-2.8F, 1.9F, -74.0F, 0.8F, 0.24F, 13.0F)
        4 => (2.6F, 2.1F, -98.0F, 0.52F, 0.14F, 10.6F)
        5 => (0.0F, 3.0F, -122.0F, 0.52F, 0.16F, 13.6F)
        _ => (-2.4F, 2.15F, -1.1F, 0.58F, 0.16F, 10.8F)
      }
    1 => (0.0F, 2.9F, 0.0F, 0.5F, 0.12F, 14.8F)
    _ => (1.4F, 1.85F, -1.1F, 0.58F, 0.16F, 10.6F)
  }
}

///|
fn finish_travel(store : Studio) -> Unit {
  if store.travel < 1.0F {
    store.travel = 1.0F
    let (tx, ty, tz, yaw, pitch, dist) = station_spec(store)
    store.orbit.target = @moonmath.Vec3::new(tx, ty, tz)
    store.orbit.yaw = yaw
    store.orbit.pitch = pitch
    store.orbit.distance = dist
  }
}

///|
fn start_travel(store : Studio, station : Int32) -> Unit {
  let spec = station_spec(store)
  store.from_tx = store.orbit.target.x
  store.from_ty = store.orbit.target.y
  store.from_tz = store.orbit.target.z
  store.from_yaw = store.orbit.yaw
  store.from_pitch = store.orbit.pitch
  store.from_dist = store.orbit.distance
  store.station = station
  let _ = spec
  store.shadow_dirty = true
  store.travel = 0.0F
}

///|
fn advance(store : Studio, dt_ms : Int32) -> Unit {
  let mut dt = Float::from_int(dt_ms) / 1000.0F
  if dt < 0.0F {
    dt = 0.0F
  }
  if dt > 0.12F {
    dt = 0.12F
  }
  if !store.motion {
    dt = 0.0F
    if store.travel < 1.0F {
      store.travel = 1.0F
      finish_travel(store)
    }
  }
  store.time = store.time + dt
  store.idle = store.idle + dt
  if store.travel < 1.0F {
    store.travel = clamp_f(store.travel + dt / 1.25F, 0.0F, 1.0F)
    let t = smooth(store.travel)
    let (tx, ty, tz, yaw, pitch, dist) = station_spec(store)
    let arc = Float::from_double(@math.sin((t * 3.1415927F).to_double())) * 2.2F
    store.orbit.target = @moonmath.Vec3::new(
      store.from_tx + (tx - store.from_tx) * t,
      store.from_ty + (ty - store.from_ty) * t,
      store.from_tz + (tz - store.from_tz) * t,
    )
    store.orbit.yaw = store.from_yaw + (yaw - store.from_yaw) * t
    store.orbit.pitch = store.from_pitch + (pitch - store.from_pitch) * t
    store.orbit.distance = store.from_dist + (dist - store.from_dist) * t + arc
    if store.travel >= 1.0F {
      store.orbit.target = @moonmath.Vec3::new(tx, ty, tz)
      store.orbit.yaw = yaw
      store.orbit.pitch = pitch
      store.orbit.distance = dist
    }
  } else if store.idle > 1.6F && store.motion {
    let drift = if store.mode == 1 { 0.05F } else { 0.028F }
    store.orbit.orbit(dt * drift, 0.0F)
  }
  if store.dirty {
    rebuild_scene(store)
  }
  apply_spinners(store)
}

///|
fn apply_spinners(store : Studio) -> Unit {
  for sp in store.spinners {
    if sp.id >= 0 && sp.id < store.scene.nodes.length() {
      let spin = @moonmath.Quat::from_axis_angle(
        sp.axis,
        sp.phase + store.time * sp.speed,
      )
      store.scene.nodes[sp.id].transform = {
        position: sp.base_pos,
        rotation: sp.base_rot.mul(spin),
        scale: sp.scale,
      }
    }
  }
}

///|
fn current_camera(store : Studio) -> @camera.Camera {
  let aspect = Float::from_int(store.view_w) / Float::from_int(store.view_h)
  store.orbit.to_camera(
    aspect~,
    projection=@camera.Projection::Perspective(
      fov_y=0.78F,
      near=0.12F,
      far=32.0F,
    ),
  )
}

///|
fn current_rig(store : Studio) -> @light.LightRig {
  let ambient_i = if store.dark { 0.36F } else { 0.5F }
  let amb_col = if store.dark {
    @moonrgba.Color::rgb(66, 88, 168)
  } else {
    @moonrgba.Color::rgb(255, 242, 220)
  }
  let light_col = @moonrgba.Color::rgb(255, 244, 224)
  @moon3d.new_light_rig(
    ambient=@light.AmbientLight::new(color=amb_col, intensity=ambient_i),
    directional=[
      @light.DirectionalLight::new(
        direction=@moonmath.Vec3::new(-0.46F, -1.0F, -0.52F),
        color=light_col,
        intensity=store.light_intensity,
        cast_shadows=true,
      ),
    ],
  )
}

///|
#export_name("m3d_set_motion")
pub fn m3d_set_motion(motion : Bool) -> Unit {
  st().motion = motion
}

///|
#export_name("m3d_resize")
pub fn m3d_resize(width : Int32, height : Int32) -> Unit {
  let store = st()
  store.fb.resize(width, height)
  store.view_w = store.fb.width
  store.view_h = store.fb.height
}

///|
/// Sets the viewport aspect for the camera without allocating a CPU
/// framebuffer; the GPU stage calls this on resize.
#export_name("m3d_set_viewport")
pub fn m3d_set_viewport(width : Int32, height : Int32) -> Unit {
  let store = st()
  store.view_w = if width < 8 { 8 } else { width }
  store.view_h = if height < 8 { 8 } else { height }
}

///|
#export_name("m3d_set_mode")
pub fn m3d_set_mode(mode : Int32) -> Unit {
  let store = st()
  let next = if mode < 0 { 0 } else if mode > 2 { 2 } else { mode }
  if store.mode != next {
    store.mode = next
    store.station = 0
    store.dirty = true
    rebuild_scene(store)
    finish_travel(store)
    let (tx, ty, tz, yaw, pitch, dist) = station_spec(store)
    store.orbit.target = @moonmath.Vec3::new(tx, ty, tz)
    store.orbit.yaw = yaw
    store.orbit.pitch = pitch
    store.orbit.distance = dist
    store.idle = 0.0F
  }
}

///|
#export_name("m3d_set_station")
pub fn m3d_set_station(index : Int32) -> Unit {
  let store = st()
  if store.mode != 0 {
    return
  }
  let target = if index < 0 { 0 } else if index > 5 { 5 } else { index }
  if target == store.station && store.travel >= 1.0F {
    return
  }
  start_travel(store, target)
  store.idle = 0.0F
}

///|
#export_name("m3d_set_theme")
pub fn m3d_set_theme(dark : Bool) -> Unit {
  let store = st()
  if store.dark != dark {
    store.dark = dark
    store.dirty = true
  }
}

///|
#export_name("m3d_set_material")
pub fn m3d_set_material(mode : Int32) -> Unit {
  let store = st()
  let next = if mode < 0 { 0 } else if mode > 2 { 2 } else { mode }
  store.mat_mode = next
  register_materials(store, store.scene)
}

///|
#export_name("m3d_set_pbr")
pub fn m3d_set_pbr(metallic : Float, roughness : Float) -> Unit {
  let store = st()
  store.metallic = clamp_f(metallic, 0.0F, 1.0F)
  store.roughness = clamp_f(roughness, 0.04F, 1.0F)
  register_materials(store, store.scene)
}

///|
#export_name("m3d_set_toon")
pub fn m3d_set_toon(bands : Int32, rim : Float) -> Unit {
  let store = st()
  store.bands = if bands < 2 { 2 } else if bands > 16 { 16 } else { bands }
  store.rim = clamp_f(rim, 0.5F, 8.0F)
  register_materials(store, store.scene)
}

///|
#export_name("m3d_set_cascades")
pub fn m3d_set_cascades(count : Int32, lambda : Float) -> Unit {
  let store = st()
  let c = if count < 1 { 1 } else if count > 4 { 4 } else { count }
  if store.cascade_count != c ||
    store.cascade_lambda != clamp_f(lambda, 0.1F, 1.0F) {
    store.cascade_count = c
    store.cascade_lambda = clamp_f(lambda, 0.1F, 1.0F)
    store.dirty = true
  }
}

///|
#export_name("m3d_set_light")
pub fn m3d_set_light(intensity : Float) -> Unit {
  st().light_intensity = clamp_f(intensity, 0.2F, 2.0F)
}

///|
#export_name("m3d_set_post")
pub fn m3d_set_post(
  bloom : Float,
  exposure : Float,
  tonemap : Int32,
  fxaa : Bool,
) -> Unit {
  let store = st()
  store.post.bloom = clamp_f(bloom, 0.0F, 1.6F)
  store.post.exposure = clamp_f(exposure, 0.3F, 3.5F)
  store.post.tonemap = if tonemap == 0 { 0 } else { 1 }
  store.post.fxaa = fxaa
}

///|
#export_name("m3d_orbit")
pub fn m3d_orbit(dx : Float, dy : Float) -> Unit {
  let store = st()
  finish_travel(store)
  store.orbit.orbit(dx, dy)
  store.idle = 0.0F
}

///|
#export_name("m3d_zoom")
pub fn m3d_zoom(delta : Float) -> Unit {
  let store = st()
  finish_travel(store)
  store.orbit.zoom(delta)
  store.idle = 0.0F
}

///|
#export_name("m3d_reset_view")
pub fn m3d_reset_view() -> Unit {
  let store = st()
  store.travel = 1.0F
  let (tx, ty, tz, yaw, pitch, dist) = station_spec(store)
  store.orbit.target = @moonmath.Vec3::new(tx, ty, tz)
  store.orbit.yaw = yaw
  store.orbit.pitch = pitch
  store.orbit.distance = dist
  store.idle = 0.0F
}

///|
#export_name("m3d_render")
pub fn m3d_render(dt_ms : Int32) -> Bytes {
  let store = st()
  advance(store, dt_ms)
  let cam = current_camera(store)
  let rig = current_rig(store)
  let rebuild_shadow = store.shadow_dirty || store.travel < 1.0F
  store.shadow_dirty = false
  render_scene(
    store.fb,
    store.shadow,
    store.scene,
    cam,
    rig,
    store.dark,
    rebuild_shadow,
    store.report,
  )
  apply_post(store.fb, store.post)
}

///|
/// Project a world point to normalised screen coordinates; returns
/// `"sx,sy,visible"`.
#export_name("m3d_project")
pub fn m3d_project(x : Float, y : Float, z : Float) -> String {
  let store = st()
  let cam = current_camera(store)
  let vp = cam.view_projection().to_array()
  let cx = vp[0] * x + vp[4] * y + vp[8] * z + vp[12]
  let cy = vp[1] * x + vp[5] * y + vp[9] * z + vp[13]
  let cz = vp[2] * x + vp[6] * y + vp[10] * z + vp[14]
  let cw = vp[3] * x + vp[7] * y + vp[11] * z + vp[15]
  if cw <= 0.001F {
    return "0.5,0.5,0"
  }
  let nx = cx / cw
  let ny = cy / cw
  let nz = cz / cw
  let sx = nx * 0.5F + 0.5F
  let sy = 0.5F - ny * 0.5F
  let vis = if nz > 0.0F && nz < 1.0F { "1" } else { "0" }
  sx.to_string() + "," + sy.to_string() + "," + vis
}

///|
/// Cast a ray from normalised device coordinates and return the nearest node
/// name through the library's BVH.
#export_name("m3d_pick")
pub fn m3d_pick(ndc_x : Float, ndc_y : Float) -> String {
  let store = st()
  let cam = current_camera(store)
  let ray = cam.screen_ray(ndc_x, ndc_y)
  let hits = store.scene.pick_ray(ray)
  for hit in hits {
    let id = hit.1
    let node = store.scene.nodes[id]
    let name = node.name
    if name == "floor" ||
      name == "plinth" ||
      name == "plinth-rim" ||
      name == "plinth-ring" {
      continue
    }
    store.picked = name
    return name
  }
  store.picked = ""
  ""
}

///|
#export_name("m3d_stats")
pub fn m3d_stats() -> String {
  let store = st()
  let mat = match store.mat_mode {
    0 => "pbr"
    1 => "toon"
    _ => "custom"
  }
  let r = store.report
  let dark = if store.dark { "true" } else { "false" }
  "{\"draws\":" +
  r.draws.to_string() +
  ",\"triangles\":" +
  r.triangles.to_string() +
  ",\"culled\":" +
  r.culled.to_string() +
  ",\"nodes\":" +
  r.nodes.to_string() +
  ",\"station\":" +
  store.station.to_string() +
  ",\"mode\":" +
  store.mode.to_string() +
  ",\"yaw\":" +
  store.orbit.yaw.to_string() +
  ",\"pitch\":" +
  store.orbit.pitch.to_string() +
  ",\"distance\":" +
  store.orbit.distance.to_string() +
  ",\"picked\":\"" +
  store.picked +
  "\",\"material\":\"" +
  mat +
  "\",\"cascades\":" +
  store.cascade_count.to_string() +
  ",\"dark\":" +
  dark +
  "}"
}

///|
/// Cascade far planes for the current settings, as a JSON array of metres.
#export_name("m3d_splits")
pub fn m3d_splits() -> String {
  let store = st()
  let splits = @light.compute_csm_splits(
    0.1F,
    42.0F,
    count=store.cascade_count,
    lambda=store.cascade_lambda,
    light_dir=@moonmath.Vec3::new(-0.4F, -1.0F, -0.3F),
  )
  let out = StringBuilder()
  out.write_string("[")
  for i in 0..<splits.length() {
    if i > 0 {
      out.write_string(",")
    }
    out.write_string(splits[i].far_z.to_string())
  }
  out.write_string("]")
  out.to_string()
}
