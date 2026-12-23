///|
fn add_spinner(
  store : Studio,
  scene : @scene.Scene,
  name : String,
  mesh : @scene.Mesh,
  material_name : String,
  x : Float,
  y : Float,
  z : Float,
  base_rot : @moonmath.Quat,
  scale : @moonmath.Vec3,
  axis : @moonmath.Vec3,
  speed : Float,
  phase : Float,
  parent~ : Int32? = None,
) -> Int32 {
  let id = put(
    scene,
    name,
    mesh,
    material_name,
    x,
    y,
    z,
    rot=base_rot,
    scale~,
    parent~,
  )
  store.spinners.push({
    id,
    base_pos: @moonmath.Vec3::new(x, y, z),
    base_rot,
    scale,
    axis,
    speed,
    phase,
  })
  id
}

///|
fn add_root(
  store : Studio,
  scene : @scene.Scene,
  name : String,
  x : Float,
  y : Float,
  z : Float,
) -> Int32 {
  let id = scene.add_node(
    name,
    transform=trs(
      @moonmath.Vec3::new(x, y, z),
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
    ),
  )
  store.spinners.push({
    id,
    base_pos: @moonmath.Vec3::new(x, y, z),
    base_rot: @moonmath.Quat::identity(),
    scale: @moonmath.Vec3::one(),
    axis: @moonmath.Vec3::unit_y(),
    speed: 0.22F,
    phase: 0.0F,
  })
  id
}

///|
fn add_plinth(
  scene : @scene.Scene,
  x : Float,
  y : Float,
  z : Float,
  radius : Float,
  mat : String,
) -> Unit {
  ignore(
    put(
      scene,
      "plinth",
      mesh_disc(radius, 40),
      mat,
      x,
      y + 0.015F,
      z,
      scale=@moonmath.Vec3::one(),
    ),
  )
  ignore(
    put(
      scene,
      "plinth-rim",
      mesh_torus(radius, 0.055F, 48, 8),
      "brass",
      x,
      y + 0.05F,
      z,
      scale=@moonmath.Vec3::one(),
    ),
  )
}

///|
fn build_promenade(store : Studio, scene : @scene.Scene) -> Unit {
  let d = store.dark
  // Continuous studio floor.
  ignore(
    put(
      scene,
      "floor",
      @scene.Mesh::plane(size=10.0F),
      "floor",
      0.0F,
      0.0F,
      -61.0F,
      scale=@moonmath.Vec3::new(5.0F, 1.0F, 38.0F),
    ),
  )
  build_hero(scene, store, 0.0F, d)
  build_scene_station(scene, store, -26.0F)
  build_materials_station(scene, store, -50.0F)
  build_light_station(scene, store, -74.0F)
  build_post_station(scene, store, -98.0F)
  build_codex_station(scene, store, -122.0F)
}

///|
fn build_hero(
  scene : @scene.Scene,
  store : Studio,
  z : Float,
  dark : Bool,
) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 5.4F, "stone")
  ignore(
    put(
      scene,
      "hero-plinth",
      @moon3d.cube(size=2.5F),
      "ink",
      0.0F,
      0.44F,
      z - 1.1F,
      scale=@moonmath.Vec3::new(1.0F, 0.36F, 1.0F),
    ),
  )
  ignore(
    put(
      scene,
      "hero-trim",
      @moon3d.cube(size=2.5F),
      "brass",
      0.0F,
      0.9F,
      z - 1.1F,
      scale=@moonmath.Vec3::new(1.06F, 0.05F, 1.06F),
    ),
  )
  let big_sphere = @scene.Mesh::uv_sphere(radius=1.38F, stacks=40, slices=64)
  ignore(
    add_spinner(
      store,
      scene,
      "hero-orb",
      big_sphere,
      "hero",
      0.0F,
      2.34F,
      z - 1.1F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.18F,
      0.4F,
    ),
  )
  let small_sphere = @scene.Mesh::uv_sphere(radius=0.92F, stacks=28, slices=44)
  ignore(
    add_spinner(
      store,
      scene,
      "hero-companion",
      small_sphere,
      "secondary",
      3.5F,
      1.55F,
      z - 1.9F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.24F,
      0.0F,
    ),
  )
  ignore(
    put(
      scene,
      "companion-plinth",
      @moon3d.cube(size=1.45F),
      "ink",
      3.5F,
      0.35F,
      z - 1.9F,
      scale=@moonmath.Vec3::new(1.0F, 0.46F, 1.0F),
    ),
  )
  ignore(
    put(
      scene,
      "companion-trim",
      @moon3d.cube(size=1.45F),
      "brass",
      3.5F,
      0.7F,
      z - 1.9F,
      scale=@moonmath.Vec3::new(1.06F, 0.07F, 1.06F),
    ),
  )
  // Dual counter-rotating astrolabe gimbal rings around the hero orb.
  let ring = mesh_torus(2.45F, 0.075F, 64, 12)
  ignore(
    add_spinner(
      store,
      scene,
      "hero-ring",
      ring,
      "brass",
      0.0F,
      2.34F,
      z - 1.1F,
      q_axis(@moonmath.Vec3::unit_x(), 1.08F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.16F,
      0.0F,
    ),
  )
  let outer_ring = mesh_torus(3.05F, 0.048F, 64, 10)
  ignore(
    add_spinner(
      store,
      scene,
      "hero-ring-outer",
      outer_ring,
      "custom_show",
      0.0F,
      2.34F,
      z - 1.1F,
      q_axis(@moonmath.Vec3::unit_z(), 0.72F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_x(),
      -0.12F,
      0.8F,
    ),
  )
  ignore(
    put(
      scene,
      "plinth-ring",
      mesh_torus(3.6F, 0.032F, 64, 8),
      "brass",
      0.0F,
      0.055F,
      z - 1.1F,
      scale=@moonmath.Vec3::one(),
    ),
  )
  // Orbiting satellites parented to a rotating root.
  let root = add_root(store, scene, "hero-orbit", 0.0F, 2.34F, z - 1.1F)
  store.spinners[store.spinners.length() - 1].base_rot = q_axis(
    @moonmath.Vec3::unit_z(),
    0.35F,
  )
  store.spinners[store.spinners.length() - 1].speed = 0.3F
  let cube = @scene.Mesh::cube(size=0.36F)
  let w0 = store.dark
  ignore(w0)
  ignore(
    put(scene, "sat-a", cube, "toon_show", 3.1F, 0.2F, 0.0F, parent=Some(root)),
  )
  ignore(
    put(
      scene,
      "sat-b",
      cube,
      "brass",
      0.0F,
      -0.1F,
      -3.1F,
      parent=Some(root),
      scale=@moonmath.Vec3::new(1.2F, 1.2F, 1.2F),
    ),
  )
  ignore(
    put(
      scene,
      "sat-c",
      cube,
      "custom_show",
      -2.7F,
      0.5F,
      1.2F,
      parent=Some(root),
      scale=@moonmath.Vec3::new(0.7F, 0.7F, 0.7F),
    ),
  )
  // Monolith and floor inlays.
  ignore(
    put(
      scene,
      "monolith",
      @moon3d.cube(size=1.0F),
      "ink",
      -4.5F,
      3.1F,
      z - 3.8F,
      scale=@moonmath.Vec3::new(0.46F, 6.2F, 0.46F),
    ),
  )
  ignore(
    put(
      scene,
      "monolith-band",
      @moon3d.cube(size=1.0F),
      "brass",
      -4.5F,
      4.4F,
      z - 3.8F,
      scale=@moonmath.Vec3::new(0.5F, 0.07F, 0.5F),
    ),
  )
  for i in 0..<7 {
    let a = Float::from_int(i) / 7.0F * 6.2831855F
    let ca = Float::from_double(@math.cos(a.to_double()))
    let sa = Float::from_double(@math.sin(a.to_double()))
    ignore(
      put(
        scene,
        "hero-pip",
        @moon3d.cube(size=0.16F),
        "glow",
        3.9F * ca,
        0.12F,
        z + 3.9F * sa,
      ),
    )
  }
  ignore(
    put(
      scene,
      "plinth-ring",
      mesh_torus(3.6F, 0.035F, 56, 6),
      "brass",
      0.0F,
      0.1F,
      z,
    ),
  )
  ignore(dark)
}

///|
fn build_scene_station(scene : @scene.Scene, store : Studio, z : Float) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 5.0F, "stone")
  ignore(
    add_spinner(
      store,
      scene,
      "scene-core",
      @scene.Mesh::uv_sphere(radius=0.58F, stacks=20, slices=32),
      "glow",
      0.0F,
      2.35F,
      z,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.5F,
      0.0F,
    ),
  )
  let cube = @scene.Mesh::cube(size=0.44F)
  let oct = mesh_octa(0.34F)
  let root_a = add_root(store, scene, "orbit-a", 0.0F, 2.35F, z)
  store.spinners[store.spinners.length() - 1].base_rot = q_axis(
    @moonmath.Vec3::unit_x(),
    0.42F,
  )
  ignore(
    put(scene, "orbit-a1", cube, "steel", 1.9F, 0.0F, 0.0F, parent=Some(root_a)),
  )
  ignore(
    put(scene, "orbit-a2", oct, "brass", -1.9F, 0.0F, 0.0F, parent=Some(root_a)),
  )
  let root_b = add_root(store, scene, "orbit-b", 0.0F, 2.35F, z)
  store.spinners[store.spinners.length() - 1].base_rot = q_axis(
    @moonmath.Vec3::unit_z(),
    -0.55F,
  )
  store.spinners[store.spinners.length() - 1].speed = -0.28F
  ignore(
    put(
      scene,
      "orbit-b1",
      cube,
      "toon_show",
      2.75F,
      0.0F,
      0.0F,
      parent=Some(root_b),
      scale=@moonmath.Vec3::new(1.3F, 1.3F, 1.3F),
    ),
  )
  ignore(
    put(scene, "orbit-b2", cube, "ink", -2.75F, 0.0F, 0.0F, parent=Some(root_b)),
  )
  ignore(
    put(
      scene,
      "orbit-b3",
      oct,
      "custom_show",
      0.0F,
      0.0F,
      2.75F,
      parent=Some(root_b),
    ),
  )
  let root_c = add_root(store, scene, "orbit-c", 0.0F, 2.35F, z)
  store.spinners[store.spinners.length() - 1].base_rot = q_axis(
    @moonmath.Vec3::unit_y(),
    0.9F,
  )
  store.spinners[store.spinners.length() - 1].speed = 0.19F
  ignore(
    put(scene, "orbit-c1", oct, "steel", 3.45F, 0.0F, 0.0F, parent=Some(root_c)),
  )
  ignore(
    put(
      scene,
      "orbit-c2",
      cube,
      "brass",
      0.0F,
      0.8F,
      -3.45F,
      parent=Some(root_c),
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "scene-ring-1",
      mesh_torus(2.3F, 0.03F, 44, 6),
      "brass",
      0.0F,
      2.35F,
      z,
      q_axis(@moonmath.Vec3::unit_x(), 1.3F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.12F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "scene-ring-2",
      mesh_torus(3.2F, 0.028F, 52, 6),
      "steel",
      0.0F,
      2.35F,
      z,
      q_axis(@moonmath.Vec3::unit_z(), 1.1F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.09F,
      0.0F,
    ),
  )
  // Scene-graph pedestals: roots with children showing hierarchy.
  ignore(
    put(
      scene,
      "scene-cube-1",
      @moon3d.cube(size=1.1F),
      "stone",
      -3.5F,
      0.56F,
      z + 1.4F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.5F),
    ),
  )
  ignore(
    put(
      scene,
      "scene-cube-2",
      @moon3d.cube(size=0.8F),
      "ink",
      3.6F,
      0.4F,
      z + 1.0F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.8F),
    ),
  )
  ignore(
    put(
      scene,
      "scene-cube-3",
      @moon3d.cube(size=0.62F),
      "brass",
      3.6F,
      1.12F,
      z + 1.0F,
      parent=Some(scene.nodes.length() - 2),
    ),
  )
}

///|
fn build_materials_station(
  scene : @scene.Scene,
  store : Studio,
  z : Float,
) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 4.6F, "stone")
  let xs : Array[Float] = [-3.15F, 0.0F, 3.15F]
  for i in 0..<3 {
    let x = xs[i]
    let zz = z - 0.4F
    ignore(
      put(
        scene,
        "mat-pedestal",
        @moon3d.cube(size=1.55F),
        "ink",
        x,
        0.36F,
        zz,
        scale=@moonmath.Vec3::new(1.0F, 0.46F, 1.0F),
      ),
    )
    ignore(
      put(
        scene,
        "mat-trim",
        @moon3d.cube(size=1.55F),
        "brass",
        x,
        0.72F,
        zz,
        scale=@moonmath.Vec3::new(1.06F, 0.07F, 1.06F),
      ),
    )
  }
  let sphere = @scene.Mesh::uv_sphere(radius=0.98F, stacks=32, slices=52)
  let id1 = add_spinner(
    store,
    scene,
    "show-pbr",
    sphere,
    "pbr_show",
    -3.15F,
    1.72F,
    z - 0.4F,
    @moonmath.Quat::identity(),
    @moonmath.Vec3::one(),
    @moonmath.Vec3::unit_y(),
    0.26F,
    0.0F,
  )
  ignore(id1)
  ignore(
    add_spinner(
      store,
      scene,
      "show-toon",
      sphere,
      "toon_show",
      0.0F,
      1.86F,
      z - 0.4F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.3F,
      1.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "show-custom",
      mesh_torus(1.02F, 0.34F, 30, 12),
      "custom_show",
      3.15F,
      1.78F,
      z - 0.4F,
      q_axis(@moonmath.Vec3::unit_x(), 1.05F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.34F,
      0.0F,
    ),
  )
  // A floating sample card over each pedestal.
  for i in 0..<3 {
    ignore(
      put(
        scene,
        "mat-card",
        @moon3d.cube(size=0.42F),
        "glow",
        xs[i],
        3.05F,
        z - 0.4F,
        rot=q_axis(@moonmath.Vec3::unit_y(), 0.7F),
      ),
    )
  }
  ignore(
    put(
      scene,
      "mat-arch-left",
      @moon3d.cube(size=1.0F),
      "ink",
      -4.4F,
      2.2F,
      z - 3.0F,
      scale=@moonmath.Vec3::new(0.34F, 4.4F, 0.34F),
    ),
  )
  ignore(
    put(
      scene,
      "mat-arch-right",
      @moon3d.cube(size=1.0F),
      "ink",
      4.4F,
      2.2F,
      z - 3.0F,
      scale=@moonmath.Vec3::new(0.34F, 4.4F, 0.34F),
    ),
  )
}
