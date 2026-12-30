// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// WGSL shader for Cook-Torrance GGX PBR-lit 3D meshes.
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
  #|const PI: f32 = 3.14159265359;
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
  #|fn d_ggx(ndh: f32, a2: f32) -> f32 {
  #|  let denom = ndh * ndh * (a2 - 1.0) + 1.0;
  #|  return a2 / (PI * denom * denom + 1e-5);
  #|}
  #|
  #|fn v_smith_ggx_correlated(ndv: f32, ndl: f32, a2: f32) -> f32 {
  #|  let gv = ndl * sqrt(ndv * ndv * (1.0 - a2) + a2);
  #|  let gl = ndv * sqrt(ndl * ndl * (1.0 - a2) + a2);
  #|  return 0.5 / max(gv + gl, 1e-5);
  #|}
  #|
  #|fn f_schlick(hdv: f32, f0: vec3<f32>) -> vec3<f32> {
  #|  let t = clamp(1.0 - hdv, 0.0, 1.0);
  #|  let t2 = t * t;
  #|  return f0 + (vec3<f32>(1.0) - f0) * (t2 * t2 * t);
  #|}
  #|
  #|@fragment
  #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
  #|  let n = normalize(in.world_normal);
  #|  let l = normalize(-u.light_dir_intensity.xyz);
  #|  let v = normalize(vec3<f32>(0.0, 0.0, 1.0));
  #|  let h = normalize(l + v);
  #|  let ndl = max(dot(n, l), 0.0);
  #|  let ndv = max(dot(n, v), 1e-4);
  #|  let ndh = max(dot(n, h), 0.0);
  #|  let hdv = max(dot(h, v), 0.0);
  #|
  #|  let metallic = clamp(u.params.x, 0.0, 1.0);
  #|  let roughness = clamp(u.params.y, 0.04, 1.0);
  #|  let ao = clamp(u.params.z, 0.0, 1.0);
  #|  let a = roughness * roughness;
  #|  let a2 = a * a;
  #|
  #|  let albedo = u.base_color.rgb;
  #|  let f0 = mix(vec3<f32>(0.04), albedo, metallic);
  #|  let d = d_ggx(ndh, a2);
  #|  let vis = v_smith_ggx_correlated(ndv, ndl, a2);
  #|  let f = f_schlick(hdv, f0);
  #|  let spec = f * (d * vis);
  #|
  #|  let kd = (vec3<f32>(1.0) - f) * (1.0 - metallic);
  #|  let diff = albedo * kd * (1.0 / PI);
  #|  let direct = (diff + spec) * (u.light_dir_intensity.w * ndl);
  #|  let ambient = albedo * (max(u.params.w, 0.12) * ao);
  #|  let color = clamp(ambient + direct, vec3<f32>(0.0), vec3<f32>(1.0));
  #|  return vec4<f32>(color, u.base_color.a);
  #|}

///|
/// WGSL shader for cel-shaded Toon 3D meshes with rim highlight.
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
  #|  let v = normalize(vec3<f32>(0.0, 0.0, 1.0));
  #|  let ndl = clamp((dot(n, l) + 1.0) * 0.5, 0.0, 1.0);
  #|  let bands = max(u.params.y, 2.0);
  #|  let step_val = floor(ndl * (bands - 1.0) + 0.5) / (bands - 1.0);
  #|  let albedo = u.base_color.rgb;
  #|  let rim = pow(clamp(1.0 - max(dot(n, v), 0.0), 0.0, 1.0), 3.0) * 0.35;
  #|  let color = mix(albedo * 0.25, albedo, step_val) + vec3<f32>(rim);
  #|  return vec4<f32>(clamp(color, vec3<f32>(0.0), vec3<f32>(1.0)), u.base_color.a);
  #|}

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
