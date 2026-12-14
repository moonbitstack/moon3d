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
  vec3 v = normalize(vec3(0.0, 0.0, 1.0));
  vec3 h = normalize(l + v);

  float ndl = max(dot(n, l), 0.0);
  float ndh = max(dot(n, h), 0.0);
  float metallic = clamp(u.params.x, 0.0, 1.0);
  float roughness = clamp(u.params.y, 0.05, 1.0);
  float shininess = mix(96.0, 8.0, roughness);
  float spec = pow(ndh, shininess) * mix(0.25, 0.85, metallic);

  vec3 albedo = u.base_color.rgb;
  vec3 ambient = albedo * max(u.params.w, 0.12);
  vec3 lit = albedo * ndl * u.light_dir_intensity.w * (1.0 - 0.5 * metallic) + vec3(spec) * mix(vec3(1.0), albedo, metallic);
  vec3 color = clamp(ambient + lit, 0.0, 1.0);
  out_color = vec4(color, u.base_color.a);
}
