// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "PbrMaterial and ToonMaterial evaluation and uniforms" {
  let pbr = @material.PbrMaterial::new(
    albedo=@moonrgba.Color::rgb(200, 60, 40),
    metallic=0.2F,
    roughness=0.35F,
  )
  let lit_pbr = @material.evaluate_pbr(
    pbr,
    @moonmath.Vec3::unit_y(),
    @moonmath.Vec3::unit_z(),
    @moonmath.Vec3::unit_y(),
    @moonrgba.Color::rgb(255, 255, 255),
  )
  let (pr, _pg, pb) = lit_pbr.rgb8()
  assert_true(pr > pb)
  assert_eq((pbr as &@material.Material).pack_uniforms().length(), 12)

  let toon = @material.ToonMaterial::new(
    albedo=@moonrgba.Color::rgb(80, 160, 240),
    bands=3,
  )
  let lit_toon = @material.evaluate_toon(
    toon,
    @moonmath.Vec3::unit_y(),
    @moonmath.Vec3::unit_z(),
    @moonmath.Vec3::unit_y(),
    @moonrgba.Color::rgb(255, 255, 255),
  )
  let (tr, _tg, tb) = lit_toon.rgb8()
  assert_true(tb > tr)
}

///|
test "MaterialRegistry accepts CustomMaterial" {
  let reg = @material.MaterialRegistry::new()
  reg.register(
    "gold",
    @material.PbrMaterial::new(metallic=1.0F, roughness=0.2F),
  )
  reg.register(
    "unlit",
    @material.CustomMaterial::new(
      "unlit",
      @moonrgba.Color::rgb(10, 20, 30),
      [1.0F],
      fn(_n, _v, _l, _lc) { @moonrgba.Color::rgb(10, 20, 30) },
    ),
  )
  assert_eq(reg.len(), 2)
  assert_eq(reg.get("unlit").unwrap().kind_name(), "unlit")
}
