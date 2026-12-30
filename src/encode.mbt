// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
