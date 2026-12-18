// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Creates an empty scene with a default PBR material registered.
pub fn new_scene() -> @scene.Scene {
  @scene.Scene::new()
}

///|
/// Creates a perspective camera looking from a position towards a target; the default aspect is 16:9.
pub fn new_camera(
  position~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
  target~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  aspect~ : Float = 16.0F / 9.0F,
) -> @camera.Camera {
  @camera.Camera::new(position~, target~, aspect~)
}

///|
/// Creates a light rig with ambient fill and one directional key light.
pub fn new_light_rig(
  ambient~ : @light.AmbientLight = @light.AmbientLight::new(),
  directional~ : Array[@light.DirectionalLight] = [
    @light.DirectionalLight::new(),
  ],
) -> @light.LightRig {
  @light.LightRig::new(ambient~, directional~)
}

///|
/// Creates an empty post-processing stack; passes run in the order they are pushed.
pub fn new_post_stack() -> @post.PostStack {
  @post.PostStack::new()
}

///|
/// Creates a metallic-roughness PBR material from albedo, metallic and roughness.
pub fn pbr(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(220, 220, 225),
  metallic~ : Float = 0.0F,
  roughness~ : Float = 0.5F,
) -> @material.PbrMaterial {
  @material.PbrMaterial::new(albedo~, metallic~, roughness~)
}

///|
/// Creates a cel-shaded Toon material from albedo and a band count.
pub fn toon(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(90, 175, 245),
  bands~ : Int32 = 3,
) -> @material.ToonMaterial {
  @material.ToonMaterial::new(albedo~, bands~)
}

///|
/// Creates an axis-aligned cube mesh centred at the origin.
pub fn cube(size~ : Float = 1.0F) -> @scene.Mesh {
  @scene.Mesh::cube(size~)
}

///|
/// Creates a UV sphere mesh centred at the origin.
pub fn uv_sphere(
  radius~ : Float = 0.5F,
  stacks~ : Int32 = 12,
  slices~ : Int32 = 24,
) -> @scene.Mesh {
  @scene.Mesh::uv_sphere(radius~, stacks~, slices~)
}

///|
/// Creates a horizontal ground plane at Y = 0.
pub fn plane(size~ : Float = 10.0F) -> @scene.Mesh {
  @scene.Mesh::plane(size~)
}

///|
/// Creates a vertical quad facing +Z.
pub fn quad(width~ : Float = 1.0F, height~ : Float = 1.0F) -> @scene.Mesh {
  @scene.Mesh::quad(width~, height~)
}
