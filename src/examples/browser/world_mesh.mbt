///|
/// The 3D studio the pages live in: procedural meshes beyond the library's
/// primitives, the themed material library, and one builder per station.

///|
priv struct Spinner {
  id : Int32
  base_pos : @moonmath.Vec3
  mut base_rot : @moonmath.Quat
  scale : @moonmath.Vec3
  axis : @moonmath.Vec3
  mut speed : Float
  phase : Float
}

///|
fn q_axis(axis : @moonmath.Vec3, radians : Float) -> @moonmath.Quat {
  @moonmath.Quat::from_axis_angle(axis, radians)
}

///|
fn trs(
  pos : @moonmath.Vec3,
  rot : @moonmath.Quat,
  scale : @moonmath.Vec3,
) -> @scene.Transform {
  { position: pos, rotation: rot, scale, }
}

///|
fn put(
  scene : @scene.Scene,
  name : String,
  mesh : @scene.Mesh,
  material_name : String,
  x : Float,
  y : Float,
  z : Float,
  rot~ : @moonmath.Quat = @moonmath.Quat::identity(),
  scale~ : @moonmath.Vec3 = @moonmath.Vec3::one(),
  parent~ : Int32? = None,
) -> Int32 {
  let tr = trs(@moonmath.Vec3::new(x, y, z), rot, scale)
  match parent {
    Some(pid) =>
      scene.add_node(name, parent=pid, transform=tr, mesh~, material_name~)
    None => scene.add_node(name, transform=tr, mesh~, material_name~)
  }
}

///|
fn push_tri(
  verts : Array[@scene.Vertex3D],
  idx : Array[UInt16],
  a : @moonmath.Vec3,
  b : @moonmath.Vec3,
  c : @moonmath.Vec3,
) -> Unit {
  let mut n = (b - a).cross(c - a)
  let centroid = @moonmath.Vec3::new(
    (a.x + b.x + c.x) / 3.0F,
    (a.y + b.y + c.y) / 3.0F,
    (a.z + b.z + c.z) / 3.0F,
  )
  if n.dot(centroid) < 0.0F {
    n = n.neg()
  }
  let nn = n.normalize_or(@moonmath.Vec3::unit_y())
  let base = verts.length()
  verts.push(@scene.Vertex3D::new(a, nn, @moonmath.Vec2::zero()))
  verts.push(@scene.Vertex3D::new(b, nn, @moonmath.Vec2::new(1.0F, 0.0F)))
  verts.push(@scene.Vertex3D::new(c, nn, @moonmath.Vec2::new(0.0F, 1.0F)))
  idx.push(base.to_uint16())
  idx.push((base + 1).to_uint16())
  idx.push((base + 2).to_uint16())
}

///|
/// Octahedron with one outward normal per face.
fn mesh_octa(radius : Float) -> @scene.Mesh {
  let top = @moonmath.Vec3::new(0.0F, radius, 0.0F)
  let bottom = @moonmath.Vec3::new(0.0F, -radius, 0.0F)
  let east = @moonmath.Vec3::new(radius, 0.0F, 0.0F)
  let west = @moonmath.Vec3::new(-radius, 0.0F, 0.0F)
  let south = @moonmath.Vec3::new(0.0F, 0.0F, radius)
  let north = @moonmath.Vec3::new(0.0F, 0.0F, -radius)
  let verts : Array[@scene.Vertex3D] = []
  let idx : Array[UInt16] = []
  push_tri(verts, idx, top, south, east)
  push_tri(verts, idx, top, east, north)
  push_tri(verts, idx, top, north, west)
  push_tri(verts, idx, top, west, south)
  push_tri(verts, idx, bottom, east, south)
  push_tri(verts, idx, bottom, north, east)
  push_tri(verts, idx, bottom, west, north)
  push_tri(verts, idx, bottom, south, west)
  @scene.Mesh::new(verts, idx)
}

///|
/// Torus lying flat in the XZ plane, ring radius `major`, tube `minor`.
fn mesh_torus(
  major : Float,
  minor : Float,
  major_seg : Int32,
  minor_seg : Int32,
) -> @scene.Mesh {
  let verts : Array[@scene.Vertex3D] = []
  let idx : Array[UInt16] = []
  for i in 0..<=major_seg {
    let u = Float::from_int(i) / Float::from_int(major_seg) * 6.2831855F
    let cu = Float::from_double(@math.cos(u.to_double()))
    let su = Float::from_double(@math.sin(u.to_double()))
    for j in 0..<=minor_seg {
      let v = Float::from_int(j) / Float::from_int(minor_seg) * 6.2831855F
      let cv = Float::from_double(@math.cos(v.to_double()))
      let sv = Float::from_double(@math.sin(v.to_double()))
      let rr = major + minor * cv
      let p = @moonmath.Vec3::new(rr * cu, minor * sv, rr * su)
      let n = @moonmath.Vec3::new(cv * cu, sv, cv * su)
      verts.push(
        @scene.Vertex3D::new(
          p,
          n,
          @moonmath.Vec2::new(
            Float::from_int(i) / Float::from_int(major_seg),
            Float::from_int(j) / Float::from_int(minor_seg),
          ),
        ),
      )
    }
  }
  let stride = minor_seg + 1
  for i in 0..<major_seg {
    for j in 0..<minor_seg {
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
  @scene.Mesh::new(verts, idx)
}

///|
/// Flat disc in XZ with its normal pointing up.
fn mesh_disc(radius : Float, segs : Int32) -> @scene.Mesh {
  let verts : Array[@scene.Vertex3D] = []
  let idx : Array[UInt16] = []
  let n = @moonmath.Vec3::unit_y()
  verts.push(
    @scene.Vertex3D::new(
      @moonmath.Vec3::zero(),
      n,
      @moonmath.Vec2::new(0.5F, 0.5F),
    ),
  )
  for i in 0..<=segs {
    let a = Float::from_int(i) / Float::from_int(segs) * 6.2831855F
    let ca = Float::from_double(@math.cos(a.to_double()))
    let sa = Float::from_double(@math.sin(a.to_double()))
    verts.push(
      @scene.Vertex3D::new(
        @moonmath.Vec3::new(radius * ca, 0.0F, radius * sa),
        n,
        @moonmath.Vec2::new(ca * 0.5F + 0.5F, sa * 0.5F + 0.5F),
      ),
    )
  }
  for i in 0..<segs {
    idx.push(0)
    idx.push((i + 2).to_uint16())
    idx.push((i + 1).to_uint16())
  }
  @scene.Mesh::new(verts, idx)
}

