// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn main {
  let orbit = @camera.OrbitController::new(distance=6.0F, yaw=0.4F, pitch=0.3F)
  let cam = orbit.to_camera(aspect=1.0F)
  let splits = @light.compute_csm_splits(0.1F, 80.0F, count=4)

  let scene = @moon3d.new_scene()
  ignore(scene.add_node("ground", mesh=Some(@moon3d.plane(size=12.0F))))
  ignore(
    scene.add_node(
      "box",
      transform=@scene.Transform::from_translation(
        @moonmath.Vec3::new(0.0F, 0.5F, 0.0F),
      ),
      mesh=Some(@moon3d.cube(size=1.0F)),
    ),
  )

  let backend = @memory.Backend::new()
  let device = @moonwgpu.Instance::new(backend~)
    .request_adapter()
    .request_device()
  let renderer = try! @moon3d.Renderer3D::new(device, 64, 64)
  ignore(try! renderer.render(scene, cam, @moon3d.new_light_rig()))

  let stack = @moon3d.new_post_stack()
  stack.push(@post.BloomPass::new())
  stack.push(@post.ToneMapPass::new())
  stack.push(@post.FxaaPass::new())
  let img = try! renderer.readback_image(post=Some(stack))
  println("csm_splits=\{splits.length()} image=\{img.width}x\{img.height}")
}
