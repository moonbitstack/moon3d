// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Oriented bounding-box projected decal descriptor.
#derive(@debug.Debug)
pub(all) struct Decal {
  inv_transform : @moonmath.Mat4
  color : @moonrgba.Color
  opacity : Float
  edge_softness : Float
}

///|
/// Creates a projected decal from its world transform matrix.
pub fn Decal::new(
  transform : @moonmath.Mat4,
  color~ : @moonrgba.Color = @moonrgba.Color::rgb(255, 255, 255),
  opacity~ : Float = 1.0F,
  edge_softness~ : Float = 0.1F,
) -> Decal {
  let inv = match transform.inverse() {
    Some(m) => m
    None => @moonmath.Mat4::identity()
  }
  let op = if opacity < 0.0F {
    0.0F
  } else if opacity > 1.0F {
    1.0F
  } else {
    opacity
  }
  let es = if edge_softness < 1.0e-4F {
    1.0e-4F
  } else if edge_softness > 0.5F {
    0.5F
  } else {
    edge_softness
  }
  { inv_transform: inv, color, opacity: op, edge_softness: es, }
}

///|
/// Projects a world-space point into the decal's local unit cube `[-0.5, 0.5]^3`.
/// Returns `Some((uv, weight))` when inside the decal volume, or `None` outside.
pub fn Decal::project_uv(
  self : Decal,
  world_pos : @moonmath.Vec3,
) -> (@moonmath.Vec2, Float)? {
  let loc = self.inv_transform.transform_point(world_pos)
  if loc.x.abs() > 0.5F || loc.y.abs() > 0.5F || loc.z.abs() > 0.5F {
    return None
  }
  let u = loc.x + 0.5F
  let v = loc.z + 0.5F
  let edge_dist = 0.5F - loc.y.abs()
  let fade = if edge_dist >= self.edge_softness {
    1.0F
  } else {
    edge_dist / self.edge_softness
  }
  Some((@moonmath.Vec2::new(u, v), fade * self.opacity))
}
