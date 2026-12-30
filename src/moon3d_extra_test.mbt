// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "root constructors fill in defaults and clamp material inputs" {
  let scene = @moon3d.new_scene()
  assert_true(scene.materials.get("default") is Some(_))
  let mat = @moon3d.pbr(metallic=1.5F, roughness=0.0F)
  assert_eq(mat.metallic, 1.0F)
  assert_eq(mat.roughness, 0.04F)
  let cel = @moon3d.toon(bands=1)
  assert_eq(cel.bands, 2)
  let cam = @moon3d.new_camera(aspect=1.5F)
  assert_eq(cam.aspect, 1.5F)
  assert_eq(@moon3d.cube(size=2.0F).triangle_count(), 12)
  assert_eq(@moon3d.plane(size=4.0F).triangle_count(), 2)
  assert_eq(@moon3d.quad(width=2.0F, height=1.0F).triangle_count(), 2)
  assert_eq(@moon3d.uv_sphere().triangle_count(), 576)
}

///|
test "renderer culls, draws and reads back through a post stack" {
  let mem = @memory.Backend::new()
  let device = @moonwgpu.Instance::new(backend=mem)
    .request_adapter()
    .request_device()
  let renderer = try! @moon3d.Renderer3D::new(device, 48, 32)
  let scene = @moon3d.new_scene()
  scene.materials.register(
    "gold",
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(255, 170, 56),
      metallic=0.4F,
      roughness=0.22F,
    ),
  )
  scene.materials.register(
    "cel",
    @moon3d.toon(albedo=@moonrgba.Color::rgb(96, 186, 248), bands=3),
  )
  ignore(
    scene.add_node("near", mesh=@moon3d.cube(size=1.2F), material_name="gold"),
  )
  ignore(
    scene.add_node(
      "mid",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.9F, 0.0F, -2.0F),
      ),
      mesh=@moon3d.uv_sphere(radius=0.9F),
      material_name="cel",
    ),
  )
  ignore(
    scene.add_node(
      "behind",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, 18.0F),
      ),
      mesh=@moon3d.cube(size=1.0F),
      material_name="cel",
    ),
  )
  let stats = try! renderer.render(
    scene,
    @moon3d.new_camera(),
    @moon3d.new_light_rig(),
  )
  assert_eq(stats.draws, 2)
  assert_eq(stats.triangles, 12 + 576)
  assert_eq(stats.culled_nodes, 1)
  let raw = try! renderer.readback_rgba()
  assert_eq(raw.length(), 48 * 32 * 4)
  let stack = @moon3d.new_post_stack()
  stack.push(@post.BloomPass::new(threshold=0.5F, intensity=0.4F))
  stack.push(@post.ToneMapPass::new(exposure=1.2F))
  stack.push(@post.FxaaPass::new())
  let out = try! renderer.readback_rgba(post=stack)
  assert_eq(out.length(), raw.length())
  let img = try! renderer.readback_image(post=stack)
  assert_eq(img.width, 48)
  assert_eq(img.height, 32)
}

///|
test "scene hierarchy composes world transforms, bounds and picks" {
  let scene = @moon3d.new_scene()
  let root = scene.add_node(
    "root",
    transform=@scene.Transform::from_translation(
      @moonmath.Vec3::new(1.0F, 0.0F, 0.0F),
    ),
  )
  let child = scene.add_node(
    "child",
    parent=root,
    transform=@scene.Transform::from_translation(
      @moonmath.Vec3::new(0.0F, 2.0F, 0.0F),
    ),
    mesh=@moon3d.cube(size=1.0F),
  )
  ignore(
    scene.add_node(
      "back",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.0F, 30.0F),
      ),
      mesh=@moon3d.cube(size=1.0F),
    ),
  )
  let world = scene.world_transform(child)
  let m = world.to_array()
  assert_eq(m[12], 1.0F)
  assert_eq(m[13], 2.0F)
  assert_eq(m[14], 0.0F)
  let b = scene.world_bounds(child).unwrap()
  assert_eq(b.min.x, 0.5F)
  assert_eq(b.max.y, 2.5F)
  let cam = @moon3d.new_camera(
    position=@moonmath.Vec3::new(1.0F, 2.0F, 6.0F),
    target=@moonmath.Vec3::new(1.0F, 2.0F, 0.0F),
  )
  let vis = scene.visible_nodes(cam.frustum().unwrap())
  assert_true(vis.contains(child))
  assert_true(!vis.contains(2))
  let hits = scene.pick_ray(cam.screen_ray(0.0F, 0.0F))
  assert_eq(hits[0].1, child)
}

///|
test "camera projections, controllers and screen rays keep their contracts" {
  let orbit = @camera.OrbitController::new(distance=6.0F, yaw=0.4F, pitch=0.3F)
  orbit.orbit(0.1F, 10.0F)
  assert_eq(orbit.pitch, 1.5F)
  orbit.orbit(-0.1F, -20.0F)
  assert_eq(orbit.pitch, -1.5F)
  orbit.zoom(-100.0F)
  assert_eq(orbit.distance, 0.5F)
  let cam = @camera.OrbitController::new(distance=6.0F, yaw=0.4F, pitch=0.3F).to_camera(
    aspect=16.0F / 9.0F,
  )
  assert_eq(cam.position.x, 2.2321532F)
  assert_eq(cam.position.y, 1.7731214F)
  assert_eq(cam.position.z, 5.279539F)
  let center = cam.screen_ray(0.0F, 0.0F)
  assert_true(center.direction.x < 0.0F)
  assert_true(center.direction.y < 0.0F)
  assert_true(center.direction.z < 0.0F)
  let ortho = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
    target=@moonmath.Vec3::zero(),
    projection=@camera.Projection::Orthographic(
      half_height=2.0F,
      near=0.1F,
      far=100.0F,
    ),
  )
  let ndc = ortho
    .projection_matrix()
    .mul_vec4(@moonmath.Vec4::new(1.0F, 1.0F, 0.0F, 1.0F))
  assert_eq(ndc.x, 0.28125F)
  assert_eq(ndc.y, 0.5F)
  let fp = @camera.FirstPersonController::new(position=@moonmath.Vec3::zero())
  assert_eq(fp.forward().z, -1.0F)
  fp.look(1.5707964F, 0.0F)
  assert_true(fp.forward().x > 0.99F)
  fp.move_local(2.0F, 0.0F, 0.0F)
  assert_true(fp.position.x > 1.9F)
  assert_true(fp.to_camera().frustum() is Some(_))
}

///|
test "PBR and Toon evaluators respond to their parameters" {
  let white = @moonrgba.Color::rgb(255, 255, 255)
  let n = @moonmath.Vec3::new(0.0F, 1.0F, 0.0F)
  let dielectric = @material.evaluate_pbr(
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(200, 120, 60),
      metallic=0.0F,
      roughness=0.5F,
    ),
    n,
    n,
    n,
    white,
  )
  let metal = @material.evaluate_pbr(
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(200, 120, 60),
      metallic=1.0F,
      roughness=0.5F,
    ),
    n,
    n,
    n,
    white,
  )
  let (dr, _, _) = dielectric.rgb8()
  let (mr, _, _) = metal.rgb8()
  assert_true(dr != mr)
  assert_true(dr > 0 && mr > 0)
  let toon = @moon3d.toon(albedo=@moonrgba.Color::rgb(96, 186, 248), bands=3)
  let shaded = @material.evaluate_toon(toon, n, n, n, white)
  let (tr, tg, tb) = shaded.rgb8()
  assert_eq(tr, 96)
  assert_eq(tg, 186)
  assert_eq(tb, 248)
  let toon5 = @moon3d.toon(albedo=@moonrgba.Color::rgb(96, 186, 248), bands=5)
  let diag = @moonmath.Vec3::new(0.707F, 0.707F, 0.0F)
  let (r5, g5, b5) = @material.evaluate_toon(toon5, diag, n, n, white).rgb8()
  assert_eq(r5, 79)
  assert_eq(g5, 152)
  assert_eq(b5, 211)
  let dark = @moonrgba.Color::rgb(0, 0, 0)
  let safe = @material.evaluate_pbr(
    @moon3d.pbr(albedo=dark),
    @moonmath.Vec3::zero(),
    @moonmath.Vec3::zero(),
    @moonmath.Vec3::zero(),
    dark,
  )
  assert_eq(safe.rgb8().0, 0)
}

///|
test "custom material runs its closure and the registry replaces names" {
  let pink = @moonrgba.Color::rgb(200, 100, 150)
  let custom = @material.CustomMaterial::new(
    "pink",
    pink,
    [1.0F, 0.0F, 0.0F, 0.0F],
    fn(_n, _v, _l, _lc) { pink },
  )
  assert_eq((custom as &@material.Material).kind_name(), "pink")
  let registry = @material.MaterialRegistry::new()
  registry.register("key", @moon3d.pbr())
  assert_eq(registry.len(), 1)
  registry.register("key", custom)
  assert_eq(registry.len(), 1)
  let bound = registry.get("key").unwrap()
  assert_eq(bound.kind_name(), "pink")
  let shaded = bound.evaluate(
    @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
    @moonmath.Vec3::new(0.0F, 0.0F, 1.0F),
    @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
    @moonrgba.Color::rgb(255, 255, 255),
  )
  let (r, g, b) = shaded.rgb8()
  assert_eq(r, 200)
  assert_eq(g, 100)
  assert_eq(b, 150)
  assert_true(registry.get("missing") is None)
}

///|
test "cascade splits stay monotonic and light attenuation windows close" {
  let splits = @light.compute_csm_splits(0.1F, 42.0F, count=4, lambda=0.72F)
  assert_eq(splits.length(), 4)
  assert_eq(splits[0].far_z, 3.2869453F)
  assert_eq(splits[1].far_z, 7.3695607F)
  assert_eq(splits[2].far_z, 15.506893F)
  assert_eq(splits[3].far_z, 42.0F)
  let two = @light.compute_csm_splits(0.1F, 42.0F, count=2, lambda=0.72F)
  assert_eq(two.length(), 2)
  assert_eq(two[0].far_z, 7.3695607F)
  assert_eq(two[1].far_z, 42.0F)
  let even = @light.compute_csm_splits(0.1F, 42.0F, count=2, lambda=1.0F)
  assert_true((even[0].far_z - 2.0493903F).abs() < 0.001F)
  assert_eq(even[1].far_z, 42.0F)
  let point = @light.PointLight::new(
    @moonmath.Vec3::new(0.0F, 2.0F, 0.0F),
    range=10.0F,
  )
  assert_true(point.attenuation(@moonmath.Vec3::new(0.0F, 1.0F, 0.0F)) > 1.9F)
  assert_eq(point.attenuation(@moonmath.Vec3::new(0.0F, 12.0F, 0.0F)), 0.0F)
  let spot = @light.SpotLight::new(
    @moonmath.Vec3::new(0.0F, 5.0F, 0.0F),
    @moonmath.Vec3::new(0.0F, -1.0F, 0.0F),
    inner_cone=0.2F,
    outer_cone=0.5F,
  )
  assert_true(spot.attenuation(@moonmath.Vec3::zero()) > 0.0F)
  assert_eq(spot.attenuation(@moonmath.Vec3::new(12.0F, 5.0F, 0.0F)), 0.0F)
  let dir = @light.DirectionalLight::new(
    direction=@moonmath.Vec3::new(0.0F, -3.0F, 3.0F),
  )
  assert_true(
    dir.direction.length() > 0.999F && dir.direction.length() < 1.001F,
  )
}

///|
test "post stack maps exposure, lifts bloom and keeps buffer shape" {
  let raw = FixedArray::make(16, b'\x40')
  for i in 0..<4 {
    raw[i * 4 + 3] = b'\xff'
  }
  let bytes = Bytes::from_array(raw)
  let aces = @post.ToneMapPass::new(
    operator=@post.ToneMapOperator::AcesFilmic,
    exposure=1.0F,
  )
  let mapped = @post.PostPass::apply(aces, 2, 2, bytes)
  assert_eq(mapped.length(), 16)
  assert_eq(mapped[0].to_int(), 96)
  assert_eq(mapped[3].to_int(), 255)
  let reinhard = @post.ToneMapPass::new(
    operator=@post.ToneMapOperator::Reinhard,
    exposure=1.0F,
  )
  let rm = @post.PostPass::apply(reinhard, 2, 2, bytes)
  assert_eq(rm[0].to_int(), 51)
  assert_true(rm[0].to_int() < mapped[0].to_int())
  let brighter = @post.PostPass::apply(
    aces,
    2,
    2,
    Bytes::from_array(FixedArray::make(16, b'\x80')),
  )
  assert_true(brighter[0].to_int() > mapped[0].to_int())
  let bloom_pass = @post.BloomPass::new(threshold=0.5F, intensity=0.5F)
  let bloom = @post.PostPass::apply(bloom_pass, 2, 2, bytes)
  assert_eq(bloom.length(), 16)
  let fxaa_pass = @post.FxaaPass::new()
  let fxaa = @post.PostPass::apply(fxaa_pass, 2, 2, bytes)
  assert_eq(fxaa.length(), 16)
  let empty = @post.PostStack::new()
  assert_eq(empty.len(), 0)
  let same = empty.run(2, 2, bytes)
  assert_eq(same.length(), 16)
  let stack = @post.PostStack::new()
  stack.push(aces)
  stack.push(@post.FxaaPass::new())
  assert_eq(stack.len(), 2)
  let chained = stack.run(2, 2, bytes)
  assert_eq(chained.length(), 16)
  assert_eq(chained[3].to_int(), 255)
}

///|
test "laws stay inside their proved bounds and keep valid clamps" {
  assert_eq(@laws.clamp_toon_bands(-3), 2)
  assert_eq(@laws.clamp_toon_bands(7), 7)
  assert_eq(@laws.clamp_toon_bands(99), 16)
  assert_eq(@laws.next_cascade_far(10, 5), 15)
  assert_eq(@laws.cull_count_bound(5, 3), 3)
  assert_eq(@laws.cull_count_bound(2, 9), 2)
  assert_eq(@laws.safe_viewport_dim(0), 1)
  assert_eq(@laws.safe_viewport_dim(640), 640)
  assert_eq(@laws.safe_viewport_dim(99999), 16384)
}

///|
test "reversed-Z, Hi-Z, LOD, tangents, tri-pick, IBL, cluster and AgX/Neutral" {
  let rcam = @camera.Camera::new(
    position=@moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
    target=@moonmath.Vec3::zero(),
    projection=@camera.Projection::PerspectiveReversedZ(
      fov_y=0.7853982F,
      near=0.1F,
    ),
  )
  assert_true(rcam.is_reversed_z())
  let p_near = rcam
    .projection_matrix()
    .mul_vec4(@moonmath.Vec4::new(0.0F, 0.0F, -0.1F, 1.0F))
  assert_true((p_near.z / p_near.w - 1.0F).abs() < 1.0e-4F)
  let p_far = rcam
    .projection_matrix()
    .mul_vec4(@moonmath.Vec4::new(0.0F, 0.0F, -1000.0F, 1.0F))
  assert_true(p_far.z / p_far.w < 0.001F)

  let quad = @scene.Mesh::quad(width=2.0F, height=2.0F)
  let tangents = quad.compute_tangents()
  assert_eq(tangents.length(), 4)
  assert_true(tangents[0].x > 0.9F)
  let hit = quad
    .pick_triangle(
      @moonmath.Ray3::new(
        @moonmath.Vec3::new(0.0F, 0.0F, 3.0F),
        @moonmath.Vec3::new(0.0F, 0.0F, -1.0F),
      ),
    )
    .unwrap()
  assert_true((hit.t - 3.0F).abs() < 1.0e-4F)

  let hiz = @scene.HiZBuffer::build(4, 4, Array::make(16, 0.3F))
  assert_true(hiz.is_occluded(0.1F, 0.1F, 0.9F, 0.9F, 0.5F))
  assert_true(!hiz.is_occluded(0.1F, 0.1F, 0.9F, 0.9F, 0.2F))

  let lod = @scene.LodGroup::new([5.0F, 15.0F, 40.0F])
  assert_eq(lod.select(2.0F), 0)
  assert_eq(lod.select(10.0F), 1)
  assert_eq(lod.select(100.0F), 3)

  let ibl = @material.IblEnv::uniform(@moonmath.Vec3::new(0.5F, 0.6F, 0.7F))
  let irr = ibl.eval_irradiance(@moonmath.Vec3::unit_y())
  assert_true((irr.x - 0.5F).abs() < 1.0e-3F)
  let (brdf_s, brdf_b) = @material.env_brdf_approx(0.8F, 0.3F)
  assert_true(brdf_s >= 0.0F && brdf_s <= 1.0F)
  assert_true(brdf_b >= 0.0F && brdf_b <= 1.0F)

  let grid = @light.ClusterGrid::new(nx=4, ny=4, nz=4)
  assert_eq(grid.count(), 64)
  grid.insert_range(7, 1, 2, 1, 2, 0, 1)
  assert_eq(grid.buckets[grid.index_of(1, 1, 0)].length(), 1)
  assert_true(@light.pcss_penumbra(10.0F, 2.0F, 1.0F) > 3.9F)

  let neu = @post.tonemap_channel(
    0.5F,
    @post.ToneMapOperator::KhronosPbrNeutral,
  )
  assert_true((neu - 0.5F).abs() < 1.0e-4F)
  let agx = @post.tonemap_channel(0.8F, @post.ToneMapOperator::AgX)
  assert_true(agx > 0.0F && agx <= 1.0F)
}
