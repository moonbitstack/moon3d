#version 450

layout(set = 0, binding = 0) uniform Uniforms {
  mat4 mvp;
  mat4 model;
  vec4 light_dir_intensity;
  vec4 base_color;
  vec4 params;
} u;

layout(location = 0) in vec3 v_world_normal;
layout(location = 1) in vec2 v_uv;
layout(location = 2) in vec3 v_world_pos;

layout(location = 0) out vec4 out_color;

void main() {
  vec3 n = normalize(v_world_normal);
  vec3 l = normalize(-u.light_dir_intensity.xyz);
  float ndl = clamp((dot(n, l) + 1.0) * 0.5, 0.0, 1.0);
  float bands = max(u.params.y, 2.0);
  float step_val = floor(ndl * (bands - 1.0) + 0.5) / (bands - 1.0);
  vec3 albedo = u.base_color.rgb;
  vec3 color = mix(albedo * 0.25, albedo, step_val);
  out_color = vec4(clamp(color, 0.0, 1.0), u.base_color.a);
}
