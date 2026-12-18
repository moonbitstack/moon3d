// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// WGSL shader for PBR-lit 3D meshes.
pub let mesh_pbr_wgsl : String =
  #|struct Uniforms {
  #|  mvp: mat4x4<f32>,
  #|  model: mat4x4<f32>,
  #|  light_dir_intensity: vec4<f32>,
  #|  base_color: vec4<f32>,
  #|  params: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: Uniforms;
  #|
  #|struct VsOut {
  #|  @builtin(position) pos: vec4<f32>,
  #|  @location(0) world_normal: vec3<f32>,
  #|  @location(1) uv: vec2<f32>,
  #|  @location(2) world_pos: vec3<f32>,
  #|}
  #|
  #|@vertex
  #|fn vs_main(
  #|  @location(0) pos: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|) -> VsOut {
  #|  var out: VsOut;
  #|  let world = u.model * vec4<f32>(pos, 1.0);
  #|  out.world_pos = world.xyz;
  #|  out.world_normal = normalize((u.model * vec4<f32>(normal, 0.0)).xyz);
  #|  out.uv = uv;
  #|  out.pos = u.mvp * vec4<f32>(pos, 1.0);
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
  #|  let n = normalize(in.world_normal);
  #|  let l = normalize(-u.light_dir_intensity.xyz);
  #|  let v = normalize(vec3<f32>(0.0, 0.0, 1.0));
  #|  let h = normalize(l + v);
  #|  let ndl = max(dot(n, l), 0.0);
  #|  let ndh = max(dot(n, h), 0.0);
  #|  let metallic = clamp(u.params.x, 0.0, 1.0);
  #|  let roughness = clamp(u.params.y, 0.05, 1.0);
  #|  let shininess = mix(96.0, 8.0, roughness);
  #|  let spec = pow(ndh, shininess) * mix(0.25, 0.85, metallic);
  #|  let albedo = u.base_color.rgb;
  #|  let ambient = albedo * max(u.params.w, 0.12);
  #|  let lit = albedo * ndl * u.light_dir_intensity.w * (1.0 - 0.5 * metallic) + vec3<f32>(spec) * mix(vec3<f32>(1.0), albedo, metallic);
  #|  let color = clamp(ambient + lit, vec3<f32>(0.0), vec3<f32>(1.0));
  #|  return vec4<f32>(color, u.base_color.a);
  #|}

///|
/// WGSL shader for cel-shaded Toon 3D meshes.
pub let mesh_toon_wgsl : String =
  #|struct Uniforms {
  #|  mvp: mat4x4<f32>,
  #|  model: mat4x4<f32>,
  #|  light_dir_intensity: vec4<f32>,
  #|  base_color: vec4<f32>,
  #|  params: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> u: Uniforms;
  #|
  #|struct VsOut {
  #|  @builtin(position) pos: vec4<f32>,
  #|  @location(0) world_normal: vec3<f32>,
  #|  @location(1) uv: vec2<f32>,
  #|  @location(2) world_pos: vec3<f32>,
  #|}
  #|
  #|@vertex
  #|fn vs_main(
  #|  @location(0) pos: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|) -> VsOut {
  #|  var out: VsOut;
  #|  let world = u.model * vec4<f32>(pos, 1.0);
  #|  out.world_pos = world.xyz;
  #|  out.world_normal = normalize((u.model * vec4<f32>(normal, 0.0)).xyz);
  #|  out.uv = uv;
  #|  out.pos = u.mvp * vec4<f32>(pos, 1.0);
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
  #|  let n = normalize(in.world_normal);
  #|  let l = normalize(-u.light_dir_intensity.xyz);
  #|  let ndl = clamp((dot(n, l) + 1.0) * 0.5, 0.0, 1.0);
  #|  let bands = max(u.params.y, 2.0);
  #|  let step_val = floor(ndl * (bands - 1.0) + 0.5) / (bands - 1.0);
  #|  let albedo = u.base_color.rgb;
  #|  let color = mix(albedo * 0.25, albedo, step_val);
  #|  return vec4<f32>(clamp(color, vec3<f32>(0.0), vec3<f32>(1.0)), u.base_color.a);
  #|}

///|
/// Frame draw statistics returned by `Renderer3D::render`.
#derive(Eq, @debug.Debug)
pub(all) struct RenderStats {
  draws : Int32
  triangles : Int32
  culled_nodes : Int32
}

///|
fn push_f32_le(out : Array[Byte], value : Float) -> Unit {
  let bits = value.reinterpret_as_uint()
  for i in 0..<4 {
    out.push(((bits >> (i * 8)) & 0xFFU).to_byte())
  }
}

///|
fn push_u16_le(out : Array[Byte], value : UInt16) -> Unit {
  let v = value.to_int()
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn check_shader(shader : @moonwgpu.ShaderModule) -> Unit raise @core.Refused {
  let info = shader.get_compilation_info()
  for msg in info.messages {
    if msg.kind == @types.CompilationMessageType::Error {
      raise @core.invalid(
        @types.ErrorKind::InvalidShaderModule,
        "shader",
        "valid shader module",
        msg.message,
      )
    }
  }
}

///|
#cfg(target="native")
fn create_mesh_shaders(
  device : @moonwgpu.Device,
) -> (
  @moonwgpu.ShaderModule,
  @moonwgpu.ShaderModule,
  @moonwgpu.ShaderModule,
  String,
  String,
) raise @core.Refused {
  let vs = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::spirv(
      label="moon3d-mesh-vs",
      words=mesh_vertex_spv,
    ),
  )
  check_shader(vs)
  let pbr_fs = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::spirv(
      label="moon3d-pbr-fs",
      words=pbr_fragment_spv,
    ),
  )
  check_shader(pbr_fs)
  let toon_fs = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::spirv(
      label="moon3d-toon-fs",
      words=toon_fragment_spv,
    ),
  )
  check_shader(toon_fs)
  (vs, pbr_fs, toon_fs, "main", "main")
}

///|
#cfg(not(target="native"))
fn create_mesh_shaders(
  device : @moonwgpu.Device,
) -> (
  @moonwgpu.ShaderModule,
  @moonwgpu.ShaderModule,
  @moonwgpu.ShaderModule,
  String,
  String,
) raise @core.Refused {
  let pbr_mod = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::wgsl(
      label="moon3d-pbr",
      source=mesh_pbr_wgsl,
    ),
  )
  check_shader(pbr_mod)
  let toon_mod = device.create_shader_module(
    descriptor=@types.ShaderModuleDescriptor::wgsl(
      label="moon3d-toon",
      source=mesh_toon_wgsl,
    ),
  )
  check_shader(toon_mod)
  (pbr_mod, pbr_mod, toon_mod, "vs_main", "fs_main")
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
fn encode_mesh_vertices(mesh : @scene.Mesh) -> Bytes {
  let out : Array[Byte] = Array(capacity=mesh.vertices.length() * 32)
  for v in mesh.vertices {
    push_f32_le(out, v.position.x)
    push_f32_le(out, v.position.y)
    push_f32_le(out, v.position.z)
    push_f32_le(out, v.normal.x)
    push_f32_le(out, v.normal.y)
    push_f32_le(out, v.normal.z)
    push_f32_le(out, v.uv.x)
    push_f32_le(out, v.uv.y)
  }
  Bytes::from_array(out)
}

///|
fn encode_mesh_indices(mesh : @scene.Mesh) -> Bytes {
  let out : Array[Byte] = Array(capacity=mesh.indices.length() * 2 + 4)
  for idx in mesh.indices {
    push_u16_le(out, idx)
  }
  while out.length() % 4 != 0 {
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
fn encode_uniforms(
  mvp : @moonmath.Mat4,
  model : @moonmath.Mat4,
  lights : @light.LightRig,
  mat : &@material.Material,
) -> Bytes {
  let out : Array[Byte] = Array(capacity=160)
  for f in mvp.to_array() {
    push_f32_le(out, f)
  }
  for f in model.to_array() {
    push_f32_le(out, f)
  }
  let (lx, ly, lz, li) = if lights.directional.length() > 0 {
    let d = lights.directional[0]
    (d.direction.x, d.direction.y, d.direction.z, d.intensity)
  } else {
    (-0.4F, -1.0F, -0.3F, 1.5F)
  }
  push_f32_le(out, lx)
  push_f32_le(out, ly)
  push_f32_le(out, lz)
  push_f32_le(out, li)

  let c = mat.base_color()
  let (cr, cg, cb) = c.rgb8()
  push_f32_le(out, Float::from_double(cr.to_double() / 255.0))
  push_f32_le(out, Float::from_double(cg.to_double() / 255.0))
  push_f32_le(out, Float::from_double(cb.to_double() / 255.0))
  push_f32_le(out, Float::from_double(c.alpha))

  let packed = mat.pack_uniforms()
  let p0 = if packed.length() > 4 { packed[4] } else { 0.0F }
  let p1 = if packed.length() > 5 { packed[5] } else { 0.5F }
  let p2 = if packed.length() > 6 { packed[6] } else { 1.0F }
  push_f32_le(out, p0)
  push_f32_le(out, p1)
  push_f32_le(out, p2)
  push_f32_le(out, lights.ambient.intensity)
  Bytes::from_array(out)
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
