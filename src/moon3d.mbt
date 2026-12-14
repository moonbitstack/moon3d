// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub fn new_scene() -> @scene.Scene {
  @scene.Scene::new()
}

///|
pub fn new_camera(
  position~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.0F, 0.0F, 5.0F),
  target~ : @moonmath.Vec3 = @moonmath.Vec3::zero(),
  aspect~ : Float = 16.0F / 9.0F,
) -> @camera.Camera {
  @camera.Camera::new(position~, target~, aspect~)
}

///|
pub fn new_light_rig(
  ambient~ : @light.AmbientLight = @light.AmbientLight::new(),
  directional~ : Array[@light.DirectionalLight] = [
    @light.DirectionalLight::new(),
  ],
) -> @light.LightRig {
  @light.LightRig::new(ambient~, directional~)
}

///|
pub fn new_post_stack() -> @post.PostStack {
  @post.PostStack::new()
}

///|
pub fn pbr(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(220, 220, 225),
  metallic~ : Float = 0.0F,
  roughness~ : Float = 0.5F,
) -> @material.PbrMaterial {
  @material.PbrMaterial::new(albedo~, metallic~, roughness~)
}

///|
pub fn toon(
  albedo~ : @moonrgba.Color = @moonrgba.Color::rgb(90, 175, 245),
  bands~ : Int32 = 3,
) -> @material.ToonMaterial {
  @material.ToonMaterial::new(albedo~, bands~)
}

///|
pub fn cube(size~ : Float = 1.0F) -> @scene.Mesh {
  @scene.Mesh::cube(size~)
}

///|
pub fn uv_sphere(
  radius~ : Float = 0.5F,
  stacks~ : Int32 = 12,
  slices~ : Int32 = 24,
) -> @scene.Mesh {
  @scene.Mesh::uv_sphere(radius~, stacks~, slices~)
}

///|
pub fn plane(size~ : Float = 10.0F) -> @scene.Mesh {
  @scene.Mesh::plane(size~)
}

///|
pub fn quad(width~ : Float = 1.0F, height~ : Float = 1.0F) -> @scene.Mesh {
  @scene.Mesh::quad(width~, height~)
}
