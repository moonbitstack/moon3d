///|
fn build_light_station(scene : @scene.Scene, store : Studio, z : Float) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 5.2F, "stone")
  ignore(
    put(
      scene,
      "light-orb",
      @scene.Mesh::uv_sphere(radius=1.2F, stacks=32, slices=52),
      "steel",
      0.0F,
      1.95F,
      z - 0.2F,
    ),
  )
  ignore(
    put(
      scene,
      "light-cube-1",
      @moon3d.cube(size=1.9F),
      "ink",
      2.7F,
      0.95F,
      z + 0.7F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.5F),
    ),
  )
  ignore(
    put(
      scene,
      "light-cube-2",
      @moon3d.cube(size=1.45F),
      "brass",
      -2.7F,
      0.74F,
      z - 0.5F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.32F),
    ),
  )
  ignore(
    put(
      scene,
      "light-slab",
      @moon3d.cube(size=1.0F),
      "ink",
      -0.9F,
      1.65F,
      z + 2.3F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.22F),
      scale=@moonmath.Vec3::new(0.44F, 3.3F, 0.44F),
    ),
  )
  ignore(
    put(
      scene,
      "light-cube-3",
      @moon3d.cube(size=1.2F),
      "toon_show",
      0.7F,
      0.6F,
      z - 2.5F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.8F),
    ),
  )
  ignore(
    put(
      scene,
      "light-sun",
      @scene.Mesh::uv_sphere(radius=0.46F, stacks=18, slices=28),
      "sun",
      3.7F,
      5.1F,
      z - 3.4F,
    ),
  )
  ignore(
    put(
      scene,
      "light-sun-ring",
      mesh_torus(0.92F, 0.045F, 36, 6),
      "glow",
      3.7F,
      5.1F,
      z - 3.4F,
      rot=q_axis(@moonmath.Vec3::new(1.0F, 0.3F, 0.0F), 1.2F),
    ),
  )
  // Cascade rings from the library's split solver.
  let far = 42.0F
  let splits = @light.compute_csm_splits(
    0.1F,
    far,
    count=store.cascade_count,
    lambda=store.cascade_lambda,
    light_dir=@moonmath.Vec3::new(-0.4F, -1.0F, -0.3F),
    focus_center=@moonmath.Vec3::new(0.0F, 1.0F, z),
  )
  let mats : Array[String] = ["glow", "steel", "brass", "emit_cyan"]
  for i in 0..<splits.length() {
    let f = splits[i].far_z
    let radius = 1.15F + f.sqrt() * 0.62F
    ignore(
      put(
        scene,
        "cascade-ring",
        mesh_torus(radius, 0.042F, 56, 6),
        mats[i % 4],
        0.0F,
        0.075F,
        z + 0.1F * Float::from_int(i),
      ),
    )
    // A small marker post at the ring's near edge.
    ignore(
      put(
        scene,
        "cascade-post",
        @moon3d.cube(size=0.22F),
        mats[i % 4],
        radius * 0.72F,
        0.4F,
        z + radius * 0.72F,
        rot=q_axis(@moonmath.Vec3::unit_y(), 0.7F),
        scale=@moonmath.Vec3::new(1.0F, 3.0F, 1.0F),
      ),
    )
  }
}

///|
fn build_post_station(scene : @scene.Scene, store : Studio, z : Float) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 4.8F, "stone")
  ignore(
    put(
      scene,
      "post-slab-1",
      @moon3d.cube(size=1.0F),
      "ink",
      -3.4F,
      2.2F,
      z - 3.3F,
      scale=@moonmath.Vec3::new(0.4F, 4.4F, 0.4F),
    ),
  )
  ignore(
    put(
      scene,
      "post-slab-2",
      @moon3d.cube(size=1.0F),
      "ink",
      0.0F,
      2.75F,
      z - 4.2F,
      scale=@moonmath.Vec3::new(0.44F, 5.5F, 0.44F),
    ),
  )
  ignore(
    put(
      scene,
      "post-slab-3",
      @moon3d.cube(size=1.0F),
      "ink",
      3.4F,
      2.2F,
      z - 3.3F,
      scale=@moonmath.Vec3::new(0.4F, 4.4F, 0.4F),
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "post-warm",
      @scene.Mesh::uv_sphere(radius=1.05F, stacks=30, slices=48),
      "emit_white",
      0.0F,
      2.05F,
      z,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      0.2F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "post-cyan",
      @scene.Mesh::uv_sphere(radius=0.66F, stacks=20, slices=32),
      "emit_cyan",
      -1.95F,
      1.36F,
      z + 0.45F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      -0.3F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "post-red",
      @scene.Mesh::uv_sphere(radius=0.52F, stacks=20, slices=32),
      "emit_red",
      1.85F,
      1.18F,
      z + 0.2F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      0.34F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "post-spark",
      @scene.Mesh::uv_sphere(radius=0.34F, stacks=14, slices=22),
      "emit_white",
      1.15F,
      3.0F,
      z - 0.7F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      0.4F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "post-ring",
      mesh_torus(2.5F, 0.055F, 48, 8),
      "steel",
      0.0F,
      2.05F,
      z,
      q_axis(@moonmath.Vec3::unit_x(), 1.05F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      0.16F,
      0.0F,
    ),
  )
  ignore(
    put(
      scene,
      "post-cube-1",
      @moon3d.cube(size=1.15F),
      "ink",
      -3.2F,
      0.58F,
      z + 1.5F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.4F),
    ),
  )
  ignore(
    put(
      scene,
      "post-cube-2",
      @moon3d.cube(size=0.9F),
      "brass",
      3.3F,
      0.46F,
      z + 1.3F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.65F),
    ),
  )
}

///|
fn build_codex_station(scene : @scene.Scene, store : Studio, z : Float) -> Unit {
  add_plinth(scene, 0.0F, 0.0F, z, 5.6F, "stone")
  ignore(
    add_spinner(
      store,
      scene,
      "codex-crystal",
      mesh_octa(2.05F),
      "crystal",
      0.0F,
      2.75F,
      z,
      q_axis(@moonmath.Vec3::unit_y(), 0.4F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.16F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "codex-crystal-2",
      mesh_octa(1.35F),
      "brass",
      0.0F,
      2.75F,
      z,
      q_axis(@moonmath.Vec3::unit_x(), 0.5F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::new(0.4F, 1.0F, 0.0F),
      -0.24F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "codex-core",
      @scene.Mesh::uv_sphere(radius=0.52F, stacks=20, slices=32),
      "glow",
      0.0F,
      2.75F,
      z,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.4F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "codex-ring-1",
      mesh_torus(2.9F, 0.035F, 52, 6),
      "brass",
      0.0F,
      2.75F,
      z,
      q_axis(@moonmath.Vec3::unit_x(), 1.15F),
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
      "codex-ring-2",
      mesh_torus(3.55F, 0.03F, 56, 6),
      "steel",
      0.0F,
      2.75F,
      z,
      q_axis(@moonmath.Vec3::unit_z(), 1.0F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.085F,
      0.5F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "codex-ring-3",
      mesh_torus(4.15F, 0.026F, 60, 6),
      "emit_cyan",
      0.0F,
      2.75F,
      z,
      q_axis(@moonmath.Vec3::unit_x(), -0.55F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.06F,
      1.2F,
    ),
  )
  // Arc of standing tablets behind the crystal.
  for i in 0..<7 {
    let a = -1.05F + Float::from_int(i) / 6.0F * 2.1F
    let ca = Float::from_double(@math.cos(a.to_double()))
    let sa = Float::from_double(@math.sin(a.to_double()))
    let h = 1.5F + Float::from_int(i % 3) * 0.35F
    ignore(
      put(
        scene,
        "codex-tablet",
        @moon3d.cube(size=1.0F),
        if i % 2 == 0 {
          "ink"
        } else {
          "stone"
        },
        sa * 4.6F,
        h * 0.75F,
        z - ca * 4.6F,
        rot=q_axis(@moonmath.Vec3::unit_y(), -a),
        scale=@moonmath.Vec3::new(1.05F, h, 0.14F),
      ),
    )
  }
  let root = add_root(store, scene, "codex-orbit", 0.0F, 2.75F, z)
  store.spinners[store.spinners.length() - 1].base_rot = q_axis(
    @moonmath.Vec3::unit_x(),
    -0.35F,
  )
  store.spinners[store.spinners.length() - 1].speed = 0.22F
  for i in 0..<5 {
    let a = Float::from_int(i) / 5.0F * 6.2831855F
    let ca = Float::from_double(@math.cos(a.to_double()))
    let sa = Float::from_double(@math.sin(a.to_double()))
    ignore(
      put(
        scene,
        "codex-float",
        @moon3d.cube(size=0.34F),
        if i % 2 == 0 {
          "brass"
        } else {
          "toon_show"
        },
        ca * 4.3F,
        (Float::from_int(i % 3) - 1.0F) * 0.9F,
        sa * 4.3F,
        parent=Some(root),
        scale=@moonmath.Vec3::new(1.0F, 1.0F, 1.0F),
      ),
    )
  }
}

///|
fn build_workbench(store : Studio, scene : @scene.Scene) -> Unit {
  let z = 0.0F
  ignore(
    put(
      scene,
      "floor",
      @scene.Mesh::plane(size=10.0F),
      "floor",
      0.0F,
      0.0F,
      z,
      scale=@moonmath.Vec3::new(3.6F, 1.0F, 3.6F),
    ),
  )
  add_plinth(scene, 0.0F, 0.0F, z, 4.9F, "stone")
  ignore(
    put(
      scene,
      "wb-plinth",
      @moon3d.cube(size=2.4F),
      "ink",
      0.0F,
      0.44F,
      z - 1.0F,
      scale=@moonmath.Vec3::new(1.0F, 0.36F, 1.0F),
    ),
  )
  ignore(
    put(
      scene,
      "wb-trim",
      @moon3d.cube(size=2.4F),
      "brass",
      0.0F,
      0.9F,
      z - 1.0F,
      scale=@moonmath.Vec3::new(1.06F, 0.05F, 1.06F),
    ),
  )
  let sphere = @scene.Mesh::uv_sphere(radius=1.32F, stacks=40, slices=64)
  ignore(
    add_spinner(
      store,
      scene,
      "wb-hero",
      sphere,
      "hero",
      0.0F,
      2.28F,
      z - 1.0F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.2F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "wb-ring",
      mesh_torus(2.25F, 0.07F, 48, 10),
      "brass",
      0.0F,
      2.28F,
      z - 1.0F,
      q_axis(@moonmath.Vec3::unit_x(), 1.05F),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.14F,
      0.0F,
    ),
  )
  let comp = @scene.Mesh::uv_sphere(radius=0.82F, stacks=28, slices=44)
  ignore(
    add_spinner(
      store,
      scene,
      "wb-companion",
      comp,
      "secondary",
      -3.25F,
      1.32F,
      z - 0.2F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.26F,
      0.0F,
    ),
  )
  ignore(
    put(
      scene,
      "wb-comp-plinth",
      @moon3d.cube(size=1.3F),
      "ink",
      -3.25F,
      0.3F,
      z - 0.2F,
      scale=@moonmath.Vec3::new(1.0F, 0.46F, 1.0F),
    ),
  )
  // Shadow casters around the hero.
  ignore(
    put(
      scene,
      "wb-cube-1",
      @moon3d.cube(size=1.35F),
      "ink",
      2.9F,
      0.67F,
      z + 0.9F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.55F),
    ),
  )
  ignore(
    put(
      scene,
      "wb-cube-2",
      @moon3d.cube(size=1.0F),
      "stone",
      3.0F,
      0.5F,
      z - 2.6F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.9F),
    ),
  )
  ignore(
    put(
      scene,
      "wb-slab",
      @moon3d.cube(size=1.0F),
      "ink",
      -1.2F,
      1.7F,
      z - 3.4F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.2F),
      scale=@moonmath.Vec3::new(0.42F, 3.4F, 0.42F),
    ),
  )
  ignore(
    put(
      scene,
      "wb-cube-3",
      @moon3d.cube(size=0.8F),
      "brass",
      -2.4F,
      0.4F,
      z + 1.9F,
      rot=q_axis(@moonmath.Vec3::unit_y(), 0.3F),
    ),
  )
  // Emissive markers for the bloom pass.
  ignore(
    add_spinner(
      store,
      scene,
      "wb-emit-warm",
      @scene.Mesh::uv_sphere(radius=0.46F, stacks=18, slices=28),
      "glow",
      -1.6F,
      3.15F,
      z - 3.1F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.2F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "wb-emit-cyan",
      @scene.Mesh::uv_sphere(radius=0.36F, stacks=16, slices=24),
      "emit_cyan",
      2.3F,
      2.75F,
      z - 3.2F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      -0.28F,
      0.0F,
    ),
  )
  ignore(
    add_spinner(
      store,
      scene,
      "wb-emit-red",
      @scene.Mesh::uv_sphere(radius=0.3F, stacks=14, slices=22),
      "emit_red",
      0.5F,
      3.6F,
      z - 3.6F,
      @moonmath.Quat::identity(),
      @moonmath.Vec3::one(),
      @moonmath.Vec3::unit_y(),
      0.32F,
      0.0F,
    ),
  )
  let far = 42.0F
  let splits = @light.compute_csm_splits(
    0.1F,
    far,
    count=store.cascade_count,
    lambda=store.cascade_lambda,
    light_dir=@moonmath.Vec3::new(-0.4F, -1.0F, -0.3F),
    focus_center=@moonmath.Vec3::new(0.0F, 1.0F, z),
  )
  let mats : Array[String] = ["glow", "steel", "brass", "emit_cyan"]
  for i in 0..<splits.length() {
    let f = splits[i].far_z
    let radius = 1.3F + f.sqrt() * 0.55F
    ignore(
      put(
        scene,
        "wb-cascade",
        mesh_torus(radius, 0.035F, 56, 6),
        mats[i % 4],
        0.0F,
        0.06F,
        z,
      ),
    )
  }
}

///|
fn build_codex(store : Studio, scene : @scene.Scene) -> Unit {
  build_codex_station(scene, store, 0.0F)
}

///|
/// Rebuild the current mode's scene and its spinners.
fn rebuild_scene(store : Studio) -> Unit {
  let scene = @scene.Scene::new()
  store.spinners = []
  match store.mode {
    0 => build_promenade(store, scene)
    1 => build_codex(store, scene)
    _ => build_workbench(store, scene)
  }
  register_materials(store, scene)
  store.scene = scene
  store.dirty = false
  store.shadow_dirty = true
}
