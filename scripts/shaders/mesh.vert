#version 450

layout(set = 0, binding = 0) uniform Uniforms {
  mat4 mvp;
  mat4 model;
  vec4 light_dir_intensity;
  vec4 base_color;
  vec4 params;
} u;

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec3 in_normal;
layout(location = 2) in vec2 in_uv;

layout(location = 0) out vec3 v_world_normal;
layout(location = 1) out vec2 v_uv;
layout(location = 2) out vec3 v_world_pos;

void main() {
  vec4 world = u.model * vec4(in_pos, 1.0);
  v_world_pos = world.xyz;
  v_world_normal = normalize((u.model * vec4(in_normal, 0.0)).xyz);
  v_uv = in_uv;
  gl_Position = u.mvp * vec4(in_pos, 1.0);
}
