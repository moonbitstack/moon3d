///|
fn silk_colour(
  n : @moonmath.Vec3,
  v : @moonmath.Vec3,
  l : @moonmath.Vec3,
  lc : @moonrgba.Color,
) -> @moonrgba.Color {
  let ndl = clamp_f((n.dot(l) + 1.0F) * 0.5F, 0.0F, 1.0F)
  let ndv = clamp_f(n.dot(v), 0.0F, 1.0F)
  let fres = 1.0F - ndv
  let wave = Float::from_double(
      @math.sin((n.x * 1.9F + n.y * 1.3F + n.z * 1.7F + ndl * 2.4F).to_double()),
    ) *
    0.5F +
    0.5F
  let (lr, _, _) = lc.rgb8()
  let gain = Float::from_int(lr) / 255.0F
  let r = (56.0F + 128.0F * ndl * (0.55F + 0.45F * wave) + 92.0F * fres * wave) *
    gain
  let g = (74.0F + 104.0F * ndl + 70.0F * wave + 54.0F * fres) * gain
  let b = (128.0F + 104.0F * ndl * (1.0F - 0.5F * wave) + 96.0F * fres) * gain
  @moonrgba.Color::rgb(
    clamp_f(r, 0.0F, 255.0F).to_int(),
    clamp_f(g, 0.0F, 255.0F).to_int(),
    clamp_f(b, 0.0F, 255.0F).to_int(),
  )
}

///|
fn rgb_theme(
  dark : Bool,
  dr : Int32,
  dg : Int32,
  db : Int32,
  lr : Int32,
  lg : Int32,
  lb : Int32,
) -> @moonrgba.Color {
  if dark {
    @moonrgba.Color::rgb(dr, dg, db)
  } else {
    @moonrgba.Color::rgb(lr, lg, lb)
  }
}

///|
fn pbr_full(
  albedo~ : @moonrgba.Color,
  metallic~ : Float = 0.0F,
  roughness~ : Float = 0.5F,
  emissive~ : @moonrgba.Color = @moonrgba.Color::rgb(0, 0, 0),
) -> @material.PbrMaterial {
  @material.PbrMaterial::new(albedo~, metallic~, roughness~, emissive~)
}

///|
fn toon_full(
  albedo~ : @moonrgba.Color,
  bands~ : Int32 = 3,
  rim_color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 255, 255),
  rim_power~ : Float = 3.0F,
) -> @material.ToonMaterial {
  @material.ToonMaterial::new(albedo~, bands~, rim_color~, rim_power~)
}

///|
/// Register the full themed material library, replacing the hero material with
/// the live settings and the cascade rings with the configured count.
fn register_materials(store : Studio, scene : @scene.Scene) -> Unit {
  let d = store.dark
  scene.materials.register(
    "floor",
    @moon3d.pbr(
      albedo=rgb_theme(d, 18, 22, 36, 176, 162, 138),
      metallic=if d { 0.12F } else { 0.0F },
      roughness=if d { 0.58F } else { 0.88F },
    ),
  )
  scene.materials.register(
    "stone",
    @moon3d.pbr(
      albedo=rgb_theme(d, 40, 46, 64, 118, 104, 86),
      metallic=0.08F,
      roughness=0.52F,
    ),
  )
  scene.materials.register(
    "ink",
    @moon3d.pbr(
      albedo=rgb_theme(d, 34, 40, 58, 38, 44, 62),
      metallic=0.18F,
      roughness=0.55F,
    ),
  )
  scene.materials.register(
    "brass",
    pbr_full(
      albedo=rgb_theme(d, 226, 174, 92, 160, 106, 34),
      metallic=0.6F,
      roughness=0.26F,
      emissive=rgb_theme(d, 22, 12, 0, 0, 0, 0),
    ),
  )
  scene.materials.register(
    "steel",
    @moon3d.pbr(
      albedo=rgb_theme(d, 150, 164, 188, 86, 96, 116),
      metallic=0.42F,
      roughness=0.3F,
    ),
  )
  scene.materials.register(
    "glow",
    pbr_full(
      albedo=@moonrgba.Color::rgb(255, 228, 178),
      metallic=0.0F,
      roughness=0.35F,
      emissive=@moonrgba.Color::rgb(255, 176, 86),
    ),
  )
  scene.materials.register(
    "sun",
    pbr_full(
      albedo=@moonrgba.Color::rgb(255, 244, 220),
      metallic=0.0F,
      roughness=0.3F,
      emissive=@moonrgba.Color::rgb(255, 214, 150),
    ),
  )
  scene.materials.register(
    "emit_cyan",
    pbr_full(
      albedo=@moonrgba.Color::rgb(150, 228, 255),
      metallic=0.08F,
      roughness=0.32F,
      emissive=@moonrgba.Color::rgb(68, 188, 255),
    ),
  )
  scene.materials.register(
    "emit_red",
    pbr_full(
      albedo=@moonrgba.Color::rgb(255, 176, 150),
      metallic=0.05F,
      roughness=0.34F,
      emissive=@moonrgba.Color::rgb(236, 96, 66),
    ),
  )
  scene.materials.register(
    "emit_white",
    pbr_full(
      albedo=@moonrgba.Color::rgb(255, 252, 244),
      metallic=0.0F,
      roughness=0.3F,
      emissive=@moonrgba.Color::rgb(255, 242, 218),
    ),
  )
  scene.materials.register(
    "crystal",
    pbr_full(
      albedo=rgb_theme(d, 138, 168, 232, 66, 96, 182),
      metallic=0.42F,
      roughness=0.2F,
      emissive=rgb_theme(d, 18, 26, 46, 0, 0, 0),
    ),
  )
  scene.materials.register(
    "pbr_show",
    @moon3d.pbr(
      albedo=@moonrgba.Color::rgb(255, 170, 56),
      metallic=store.metallic,
      roughness=store.roughness,
    ),
  )
  scene.materials.register(
    "toon_show",
    toon_full(
      albedo=@moonrgba.Color::rgb(96, 186, 248),
      bands=store.bands,
      rim_power=store.rim,
    ),
  )
  scene.materials.register(
    "custom_show",
    toon_full(
      albedo=@moonrgba.Color::rgb(224, 126, 88),
      bands=4,
      rim_color=@moonrgba.Color::rgb(255, 236, 204),
      rim_power=2.0F,
    ),
  )
  // Live hero pair: the first follows the material switch, the second shows the
  // complementary shading model.
  match store.mat_mode {
    0 => {
      scene.materials.register(
        "hero",
        @moon3d.pbr(
          albedo=@moonrgba.Color::rgb(255, 170, 56),
          metallic=store.metallic,
          roughness=store.roughness,
        ),
      )
      scene.materials.register(
        "secondary",
        toon_full(
          albedo=@moonrgba.Color::rgb(96, 186, 248),
          bands=store.bands,
          rim_power=store.rim,
        ),
      )
    }
    1 => {
      scene.materials.register(
        "hero",
        toon_full(
          albedo=@moonrgba.Color::rgb(96, 186, 248),
          bands=store.bands,
          rim_power=store.rim,
        ),
      )
      scene.materials.register(
        "secondary",
        @moon3d.pbr(
          albedo=@moonrgba.Color::rgb(255, 170, 56),
          metallic=if store.metallic > 0.8F { 0.8F } else { store.metallic },
          roughness=store.roughness,
        ),
      )
    }
    _ => {
      scene.materials.register(
        "hero",
        @material.CustomMaterial::new(
          "silk",
          @moonrgba.Color::rgb(110, 150, 240),
          [1.0F, 2.0F, 3.0F, 0.0F],
          silk_colour,
        ),
      )
      scene.materials.register(
        "secondary",
        toon_full(
          albedo=@moonrgba.Color::rgb(96, 186, 248),
          bands=store.bands,
          rim_power=store.rim,
        ),
      )
    }
  }
}

