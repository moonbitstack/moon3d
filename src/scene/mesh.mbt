// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Interleaved 3D vertex with position, normal, and UV coordinates.
#derive(Eq, @debug.Debug)
pub(all) struct Vertex3D {
  position : @moonmath.Vec3
  normal : @moonmath.Vec3
  uv : @moonmath.Vec2
}

///|
/// Creates an interleaved vertex from position, normal and UV.
pub fn Vertex3D::new(
  position : @moonmath.Vec3,
  normal : @moonmath.Vec3,
  uv : @moonmath.Vec2,
) -> Vertex3D {
  { position, normal, uv, }
}

///|
/// Indexed triangle mesh with precomputed local AABB.
#derive(Eq, @debug.Debug)
pub(all) struct Mesh {
  vertices : Array[Vertex3D]
  indices : Array[UInt16]
  bounds : @moonmath.Aabb3
}

///|
/// Builds an indexed mesh and computes its local AABB from the vertices.
pub fn Mesh::new(vertices : Array[Vertex3D], indices : Array[UInt16]) -> Mesh {
  let pts = FixedArray::makei(vertices.length(), fn(i) { vertices[i].position })
  let bounds = match @moonmath.Aabb3::from_points(pts) {
    Some(b) => b
    None => @moonmath.Aabb3::empty()
  }
  { vertices, indices, bounds, }
}

///|
/// Number of triangles in the index buffer.
pub fn Mesh::triangle_count(self : Mesh) -> Int32 {
  self.indices.length() / 3
}

///|
/// Computes orthonormal vertex tangents (XYZ direction + W handedness) from UV gradients.
pub fn Mesh::compute_tangents(self : Mesh) -> Array[@moonmath.Vec4] {
  let n = self.vertices.length()
  let tan1 = Array::make(n, @moonmath.Vec3::zero())
  let tan2 = Array::make(n, @moonmath.Vec3::zero())
  let mut k = 0
  while k + 2 < self.indices.length() {
    let i0 = self.indices[k].to_int()
    let i1 = self.indices[k + 1].to_int()
    let i2 = self.indices[k + 2].to_int()
    if i0 < n && i1 < n && i2 < n {
      let v0 = self.vertices[i0]
      let v1 = self.vertices[i1]
      let v2 = self.vertices[i2]
      let e1 = v1.position - v0.position
      let e2 = v2.position - v0.position
      let du1 = v1.uv.x - v0.uv.x
      let dv1 = v1.uv.y - v0.uv.y
      let du2 = v2.uv.x - v0.uv.x
      let dv2 = v2.uv.y - v0.uv.y
      let det = du1 * dv2 - du2 * dv1
      if det.abs() > 1.0e-8F {
        let inv = 1.0F / det
        let sdir = (e1.scale(dv2) - e2.scale(dv1)).scale(inv)
        let tdir = (e2.scale(du1) - e1.scale(du2)).scale(inv)
        tan1[i0] = tan1[i0] + sdir
        tan1[i1] = tan1[i1] + sdir
        tan1[i2] = tan1[i2] + sdir
        tan2[i0] = tan2[i0] + tdir
        tan2[i1] = tan2[i1] + tdir
        tan2[i2] = tan2[i2] + tdir
      }
    }
    k = k + 3
  }
  let out : Array[@moonmath.Vec4] = Array(capacity=n)
  for i in 0..<n {
    let nrm = self.vertices[i].normal.normalize_or(@moonmath.Vec3::unit_y())
    let t = tan1[i]
    let ortho = (t - nrm.scale(nrm.dot(t))).normalize_or(
      @moonmath.Vec3::unit_x(),
    )
    let w = if nrm.cross(t).dot(tan2[i]) < 0.0F { -1.0F } else { 1.0F }
    out.push(@moonmath.Vec4::new(ortho.x, ortho.y, ortho.z, w))
  }
  out
}

///|
/// Triangle-level ray hit in local mesh space.
#derive(Eq, @debug.Debug)
pub(all) struct TriHit {
  t : Float
  triangle : Int32
  u : Float
  v : Float
  normal : @moonmath.Vec3
}

///|
/// Nearest Möller–Trumbore ray-triangle intersection against this mesh.
pub fn Mesh::pick_triangle(
  self : Mesh,
  ray : @moonmath.Ray3,
  max_t~ : Float = 1000.0F,
) -> TriHit? {
  let mut best_t = max_t
  let mut best : TriHit? = None
  let mut tri = 0
  let mut k = 0
  while k + 2 < self.indices.length() {
    let p0 = self.vertices[self.indices[k].to_int()].position
    let p1 = self.vertices[self.indices[k + 1].to_int()].position
    let p2 = self.vertices[self.indices[k + 2].to_int()].position
    let e1 = p1 - p0
    let e2 = p2 - p0
    let h = ray.direction.cross(e2)
    let a = e1.dot(h)
    if a.abs() > 1.0e-7F {
      let f = 1.0F / a
      let s = ray.origin - p0
      let u = f * s.dot(h)
      if u >= 0.0F && u <= 1.0F {
        let q = s.cross(e1)
        let v = f * ray.direction.dot(q)
        if v >= 0.0F && u + v <= 1.0F {
          let t = f * e2.dot(q)
          if t > 1.0e-5F && t < best_t {
            best_t = t
            let nrm = e1.cross(e2).normalize_or(@moonmath.Vec3::unit_y())
            best = Some({ t, triangle: tri, u, v, normal: nrm, })
          }
        }
      }
    }
    tri = tri + 1
    k = k + 3
  }
  best
}

///|
/// Axis-aligned cube centred at the origin.
pub fn Mesh::cube(size~ : Float = 1.0F) -> Mesh {
  let h = size * 0.5F
  let faces : Array[
    (
      @moonmath.Vec3,
      @moonmath.Vec3,
      @moonmath.Vec3,
      @moonmath.Vec3,
      @moonmath.Vec3,
    ),
  ] = [
    (
      @moonmath.Vec3::new(0.0F, 0.0F, 1.0F),
      @moonmath.Vec3::new(-h, -h, h),
      @moonmath.Vec3::new(h, -h, h),
      @moonmath.Vec3::new(h, h, h),
      @moonmath.Vec3::new(-h, h, h),
    ),
    (
      @moonmath.Vec3::new(0.0F, 0.0F, -1.0F),
      @moonmath.Vec3::new(h, -h, -h),
      @moonmath.Vec3::new(-h, -h, -h),
      @moonmath.Vec3::new(-h, h, -h),
      @moonmath.Vec3::new(h, h, -h),
    ),
    (
      @moonmath.Vec3::new(1.0F, 0.0F, 0.0F),
      @moonmath.Vec3::new(h, -h, h),
      @moonmath.Vec3::new(h, -h, -h),
      @moonmath.Vec3::new(h, h, -h),
      @moonmath.Vec3::new(h, h, h),
    ),
    (
      @moonmath.Vec3::new(-1.0F, 0.0F, 0.0F),
      @moonmath.Vec3::new(-h, -h, -h),
      @moonmath.Vec3::new(-h, -h, h),
      @moonmath.Vec3::new(-h, h, h),
      @moonmath.Vec3::new(-h, h, -h),
    ),
    (
      @moonmath.Vec3::new(0.0F, 1.0F, 0.0F),
      @moonmath.Vec3::new(-h, h, h),
      @moonmath.Vec3::new(h, h, h),
      @moonmath.Vec3::new(h, h, -h),
      @moonmath.Vec3::new(-h, h, -h),
    ),
    (
      @moonmath.Vec3::new(0.0F, -1.0F, 0.0F),
      @moonmath.Vec3::new(-h, -h, -h),
      @moonmath.Vec3::new(h, -h, -h),
      @moonmath.Vec3::new(h, -h, h),
      @moonmath.Vec3::new(-h, -h, h),
    ),
  ]
  let verts : Array[Vertex3D] = []
  let idx : Array[UInt16] = []
  let mut base = 0
  for f in faces {
    let (n, p0, p1, p2, p3) = f
    verts.push(Vertex3D::new(p0, n, @moonmath.Vec2::new(0.0F, 0.0F)))
    verts.push(Vertex3D::new(p1, n, @moonmath.Vec2::new(1.0F, 0.0F)))
    verts.push(Vertex3D::new(p2, n, @moonmath.Vec2::new(1.0F, 1.0F)))
    verts.push(Vertex3D::new(p3, n, @moonmath.Vec2::new(0.0F, 1.0F)))
    let b = base.to_uint16()
    idx.push(b)
    idx.push((base + 1).to_uint16())
    idx.push((base + 2).to_uint16())
    idx.push(b)
    idx.push((base + 2).to_uint16())
    idx.push((base + 3).to_uint16())
    base = base + 4
  }
  Mesh::new(verts, idx)
}

///|
/// Horizontal ground plane in XZ at Y = 0.
pub fn Mesh::plane(size~ : Float = 10.0F) -> Mesh {
  let h = size * 0.5F
  let n = @moonmath.Vec3::unit_y()
  let verts = [
    Vertex3D::new(
      @moonmath.Vec3::new(-h, 0.0F, h),
      n,
      @moonmath.Vec2::new(0.0F, 0.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(h, 0.0F, h),
      n,
      @moonmath.Vec2::new(1.0F, 0.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(h, 0.0F, -h),
      n,
      @moonmath.Vec2::new(1.0F, 1.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(-h, 0.0F, -h),
      n,
      @moonmath.Vec2::new(0.0F, 1.0F),
    ),
  ]
  Mesh::new(verts, [0, 1, 2, 0, 2, 3])
}

///|
/// Vertical quad in XY at Z = 0 facing +Z.
pub fn Mesh::quad(width~ : Float = 1.0F, height~ : Float = 1.0F) -> Mesh {
  let hw = width * 0.5F
  let hh = height * 0.5F
  let n = @moonmath.Vec3::unit_z()
  let verts = [
    Vertex3D::new(
      @moonmath.Vec3::new(-hw, -hh, 0.0F),
      n,
      @moonmath.Vec2::new(0.0F, 0.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(hw, -hh, 0.0F),
      n,
      @moonmath.Vec2::new(1.0F, 0.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(hw, hh, 0.0F),
      n,
      @moonmath.Vec2::new(1.0F, 1.0F),
    ),
    Vertex3D::new(
      @moonmath.Vec3::new(-hw, hh, 0.0F),
      n,
      @moonmath.Vec2::new(0.0F, 1.0F),
    ),
  ]
  Mesh::new(verts, [0, 1, 2, 0, 2, 3])
}

///|
/// UV-tessellated sphere centred at the origin.
pub fn Mesh::uv_sphere(
  radius~ : Float = 0.5F,
  stacks~ : Int32 = 12,
  slices~ : Int32 = 24,
) -> Mesh {
  let st = if stacks < 4 { 4 } else { stacks }
  let sl = if slices < 6 { 6 } else { slices }
  let pi = 3.141592653589793
  let verts : Array[Vertex3D] = []
  let idx : Array[UInt16] = []
  for i = 0; i <= st; i = i + 1 {
    let v = i.to_double() / st.to_double()
    let phi = v * pi
    let sp = @math.sin(phi)
    let cp = @math.cos(phi)
    for j = 0; j <= sl; j = j + 1 {
      let u = j.to_double() / sl.to_double()
      let theta = u * 2.0 * pi
      let stheta = @math.sin(theta)
      let ctheta = @math.cos(theta)
      let nx = Float::from_double(sp * ctheta)
      let ny = Float::from_double(cp)
      let nz = Float::from_double(sp * stheta)
      let n = @moonmath.Vec3::new(nx, ny, nz)
      verts.push(
        Vertex3D::new(
          n.scale(radius),
          n,
          @moonmath.Vec2::new(Float::from_double(u), Float::from_double(v)),
        ),
      )
    }
  }
  let stride = sl + 1
  for i = 0; i < st; i = i + 1 {
    for j = 0; j < sl; j = j + 1 {
      let a = i * stride + j
      let b = (i + 1) * stride + j
      let c = (i + 1) * stride + j + 1
      let d = i * stride + j + 1
      idx.push(a.to_uint16())
      idx.push(b.to_uint16())
      idx.push(d.to_uint16())
      idx.push(b.to_uint16())
      idx.push(c.to_uint16())
      idx.push(d.to_uint16())
    }
  }
  Mesh::new(verts, idx)
}
