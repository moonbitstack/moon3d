// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Frame draw statistics returned by `Renderer3D::render`.
#derive(Eq, @debug.Debug)
pub(all) struct RenderStats {
  draws : Int32
  triangles : Int32
  culled_nodes : Int32
}

///|
/// Offscreen GPU 3D renderer built on `moonwgpu`.
pub struct Renderer3D {
  device : @moonwgpu.Device
  width : Int32
  height : Int32
  format : @types.TextureFormat
  color_target : @moonwgpu.Texture
  color_view : @moonwgpu.TextureView
  depth_target : @moonwgpu.Texture
  depth_view : @moonwgpu.TextureView
  uniform_bgl : @moonwgpu.BindGroupLayout
  pbr_pipeline : @moonwgpu.RenderPipeline
  toon_pipeline : @moonwgpu.RenderPipeline
}

///|
/// Creates an offscreen colour and depth target at `width` × `height` and compiles the PBR and Toon pipelines.
pub fn Renderer3D::new(
  device : @moonwgpu.Device,
  width : Int32,
  height : Int32,
  format~ : @types.TextureFormat = @types.TextureFormat::Rgba8unorm,
) -> Renderer3D raise @core.Refused {
  let w = if width < 1 { (1 : Int32) } else { width }
  let h = if height < 1 { (1 : Int32) } else { height }
  let color_target = device.create_texture(
    descriptor=@types.TextureDescriptor::new(
      size=@types.Extent3d::new(width=w, height=h),
      format~,
      usage=@types.TextureUsages::render_attachment() |
        @types.TextureUsages::copy_src(),
      label="moon3d-color",
    ),
  )
  let color_view = color_target.create_view()

  let depth_format = @types.TextureFormat::Depth32float
  let depth_target = device.create_texture(
    descriptor=@types.TextureDescriptor::new(
      size=@types.Extent3d::new(width=w, height=h),
      format=depth_format,
      usage=@types.TextureUsages::render_attachment(),
      label="moon3d-depth",
    ),
  )
  let depth_view = depth_target.create_view()

  let uniform_bgl = device.create_bind_group_layout(
    descriptor=@types.BindGroupLayoutDescriptor::new(entries=[
      @types.BindGroupLayoutEntry::new(
        binding=0,
        visibility=@types.ShaderStages::vertex() |
          @types.ShaderStages::fragment(),
        kind=@types.BindingLayout::Buffer(
          @types.BufferBindingLayout::new(
            kind=@types.BufferBindingType::Uniform,
          ),
        ),
      ),
    ]),
  )
  let pipeline_layout = device.create_pipeline_layout(
    descriptor=@types.PipelineLayoutDescriptor::new(bind_group_layouts=[
      uniform_bgl.id(),
    ]),
  )

  let (vs, pbr_fs, toon_fs, vs_entry, fs_entry) = create_mesh_shaders(device)
  let vbuf_layout = [
    @types.VertexBufferLayout::new(
      array_stride=32,
      step_mode=@types.VertexStepMode::Vertex,
      attributes=[
        @types.VertexAttribute::new(
          format=@types.VertexFormat::Float32x3,
          offset=0,
          shader_location=0,
        ),
        @types.VertexAttribute::new(
          format=@types.VertexFormat::Float32x3,
          offset=12,
          shader_location=1,
        ),
        @types.VertexAttribute::new(
          format=@types.VertexFormat::Float32x2,
          offset=24,
          shader_location=2,
        ),
      ],
    ),
  ]
  let depth_stencil = @types.DepthStencilState::new(
    format=depth_format,
    depth_write_enabled=true,
    depth_compare=@types.CompareFunction::Less,
  )
  let primitive = @types.PrimitiveState::new(cull_mode=@types.CullMode::None)

  let pbr_pipeline = device.create_render_pipeline(
    descriptor=@types.RenderPipelineDescriptor::new(
      layout=pipeline_layout.id(),
      vertex=@types.VertexState::new(
        shader=vs.id(),
        entry_point=vs_entry,
        buffers=vbuf_layout,
      ),
      primitive~,
      depth_stencil~,
      fragment=@types.FragmentState::new(
        shader=pbr_fs.id(),
        entry_point=fs_entry,
        targets=[@types.ColorTargetState::new(format~)],
      ),
      label="moon3d-pbr-pipeline",
    ),
  )

  let toon_pipeline = device.create_render_pipeline(
    descriptor=@types.RenderPipelineDescriptor::new(
      layout=pipeline_layout.id(),
      vertex=@types.VertexState::new(
        shader=vs.id(),
        entry_point=vs_entry,
        buffers=vbuf_layout,
      ),
      primitive~,
      depth_stencil~,
      fragment=@types.FragmentState::new(
        shader=toon_fs.id(),
        entry_point=fs_entry,
        targets=[@types.ColorTargetState::new(format~)],
      ),
      label="moon3d-toon-pipeline",
    ),
  )

  {
    device,
    width: w,
    height: h,
    format,
    color_target,
    color_view,
    depth_target,
    depth_view,
    uniform_bgl,
    pbr_pipeline,
    toon_pipeline,
  }
}

///|
priv struct StagedDraw {
  is_toon : Bool
  vb : @moonwgpu.Buffer
  ib : @moonwgpu.Buffer
  bg : @moonwgpu.BindGroup
  index_count : Int32
}

///|
/// Render all frustum-visible scene meshes using hardware depth testing.
pub fn Renderer3D::render(
  self : Renderer3D,
  scene : @scene.Scene,
  camera : @camera.Camera,
  lights : @light.LightRig,
  clear_color~ : @moonrgba.Color = @moonrgba.Color::rgb(12, 16, 24),
) -> RenderStats raise @core.Refused {
  let visible = match camera.frustum() {
    Some(f) => scene.visible_nodes(f)
    None => []
  }
  let vp = camera.view_projection()
  let staged : Array[StagedDraw] = []
  let mut total_mesh_nodes = 0
  for n in scene.nodes {
    if n.visible && n.mesh is Some(_) {
      total_mesh_nodes = total_mesh_nodes + 1
    }
  }
  let mut tris = 0

  for id in visible {
    let node = scene.nodes[id]
    match node.mesh {
      Some(mesh) =>
        if mesh.indices.length() > 0 && mesh.vertices.length() > 0 {
          let mat = match scene.materials.get(node.material_name) {
            Some(m) => m
            None =>
              match scene.materials.get("default") {
                Some(d) => d
                None => @material.PbrMaterial::new() as &@material.Material
              }
          }
          let vbytes = encode_mesh_vertices(mesh)
          let ibytes = encode_mesh_indices(mesh)
          let model = scene.world_transform(id)
          let mvp = vp * model
          let ubytes = encode_uniforms(mvp, model, lights, mat)

          let vb = self.device.create_buffer(
            descriptor=@types.BufferDescriptor::new(
              size=vbytes.length(),
              usage=@types.BufferUsages::vertex() |
                @types.BufferUsages::copy_dst(),
            ),
          )
          self.device.queue().write_buffer(buffer=vb, offset=0, data=vbytes)

          let ib = self.device.create_buffer(
            descriptor=@types.BufferDescriptor::new(
              size=ibytes.length(),
              usage=@types.BufferUsages::index() |
                @types.BufferUsages::copy_dst(),
            ),
          )
          self.device.queue().write_buffer(buffer=ib, offset=0, data=ibytes)

          let ub = self.device.create_buffer(
            descriptor=@types.BufferDescriptor::new(
              size=ubytes.length(),
              usage=@types.BufferUsages::uniform() |
                @types.BufferUsages::copy_dst(),
            ),
          )
          self.device.queue().write_buffer(buffer=ub, offset=0, data=ubytes)

          let bg = self.device.create_bind_group(
            descriptor=@types.BindGroupDescriptor::new(
              layout=self.uniform_bgl.id(),
              entries=[
                @types.BindGroupEntry::new(
                  binding=0,
                  resource=@types.BindingResource::Buffer(
                    @types.BufferBinding::new(buffer=ub.id()),
                  ),
                ),
              ],
            ),
          )
          staged.push({
            is_toon: mat.kind_name() == "toon",
            vb,
            ib,
            bg,
            index_count: mesh.indices.length(),
          })
          tris = tris + mesh.triangle_count()
        }
      None => ()
    }
  }

  let encoder = self.device.create_command_encoder(label="moon3d-frame")
  let (clr_r, clr_g, clr_b) = clear_color.rgb8()
  let clear = @types.Color::new(
    r=clr_r.to_double() / 255.0,
    g=clr_g.to_double() / 255.0,
    b=clr_b.to_double() / 255.0,
    a=clear_color.alpha,
  )
  let pass = encoder.begin_render_pass(
    descriptor=@types.RenderPassDescriptor::new(
      color_attachments=[
        @types.ColorAttachment::new(
          view=self.color_view.id(),
          load_op=@types.LoadOp::Clear,
          store=@types.StoreOp::Store,
          clear_value=clear,
        ),
      ],
      depth_stencil_attachment=@types.DepthStencilAttachment::new(
        view=self.depth_view.id(),
        depth_load_op=@types.LoadOp::Clear,
        depth_clear_value=1.0,
        depth_store=@types.StoreOp::Store,
      ),
      label="moon3d-pass",
    ),
  )
  for draw in staged {
    pass.set_pipeline(
      pipeline=if draw.is_toon { self.toon_pipeline } else { self.pbr_pipeline },
    )
    pass.set_bind_group(index=0, bind_group=draw.bg)
    pass.set_vertex_buffer(slot=0, buffer=draw.vb)
    pass.set_index_buffer(buffer=draw.ib, format=@types.IndexFormat::Uint16)
    pass.draw_indexed(
      arguments=@types.DrawIndexedArguments::new(index_count=draw.index_count),
    )
  }
  pass.end()
  self.device.queue().submit(command_buffers=[encoder.finish()])
  let culled = if total_mesh_nodes > staged.length() {
    total_mesh_nodes - staged.length()
  } else {
    0
  }
  { draws: staged.length(), triangles: tris, culled_nodes: culled, }
}

///|
/// Read back the rendered offscreen colour buffer as tightly packed RGBA8 bytes,
/// optionally applying a `PostStack`.
pub fn Renderer3D::readback_rgba(
  self : Renderer3D,
  post? : @post.PostStack,
) -> Bytes raise @core.Refused {
  let row_bytes = self.width * 4
  let aligned_row = (row_bytes + 255) / 256 * 256
  let buf_size = aligned_row * self.height
  let readback = self.device.create_buffer(
    descriptor=@types.BufferDescriptor::new(
      size=buf_size,
      usage=@types.BufferUsages::copy_dst() | @types.BufferUsages::map_read(),
    ),
  )
  let encoder = self.device.create_command_encoder(label="moon3d-readback")
  encoder.copy_texture_to_buffer(
    source=@types.TexelCopyTextureInfo::new(texture=self.color_target.id()),
    destination=@types.TexelCopyBufferInfo::new(
      buffer=readback.id(),
      layout=@types.TexelCopyBufferLayout::new(
        offset=0,
        bytes_per_row=aligned_row,
        rows_per_image=self.height,
      ),
    ),
    copy_size=@types.Extent3d::new(width=self.width, height=self.height),
  )
  self.device.queue().submit(command_buffers=[encoder.finish()])
  readback.map_read()
  let mapped = readback.get_mapped_range()
  readback.unmap()
  let out : Array[Byte] = Array(capacity=row_bytes * self.height)
  for y in 0..<self.height {
    let base = y * aligned_row
    for x in 0..<row_bytes {
      out.push(mapped[base + x])
    }
  }
  let raw = Bytes::from_array(out)
  match post {
    Some(stack) => stack.run(self.width.to_int(), self.height.to_int(), raw)
    None => raw
  }
}

///|
/// Read back the rendered frame as a `@moonimage.Image`.
pub fn Renderer3D::readback_image(
  self : Renderer3D,
  post? : @post.PostStack,
) -> @moonimage.Image raise {
  let rgba = self.readback_rgba(post?)
  @moonimage.Image::of(
    self.width,
    self.height,
    @moonimage.PixelFormat::Rgba8,
    rgba,
  )
}
