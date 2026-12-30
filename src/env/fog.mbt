// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Exponential height fog with directional Mie in-scattering.
#derive(Eq, @debug.Debug)
pub(all) struct HeightFog {
  density : Float
  height_falloff : Float
  base_height : Float
  inscatter_color : @moonmath.Vec3
}

///|
/// Creates an exponential height fog configuration.
pub fn HeightFog::new(
  density~ : Float = 0.015F,
  height_falloff~ : Float = 0.08F,
  base_height~ : Float = 0.0F,
  inscatter_color~ : @moonmath.Vec3 = @moonmath.Vec3::new(0.65F, 0.75F, 0.88F),
) -> HeightFog {
  {
    density: if density > 0.0F {
      density
    } else {
      0.0F
    },
    height_falloff: if height_falloff > 0.0F {
      height_falloff
    } else {
      0.0F
    },
    base_height,
    inscatter_color,
  }
}

///|
/// Computes fog extinction transmittance in `[0, 1]` at a distance and world altitude.
/// Returns `1.0` at distance `0` (zero fog attenuation).
pub fn HeightFog::transmittance(
  self : HeightFog,
  distance : Float,
  world_y : Float,
) -> Float {
  let d = if distance > 0.0F { distance } else { 0.0F }
  let h = world_y - self.base_height
  let height_factor = Float::from_double(
    @math.exp(
      -(self.height_falloff * (if h > 0.0F { h } else { 0.0F })).to_double(),
    ),
  )
  let optical = self.density * d * height_factor
  Float::from_double(@math.exp(-optical.to_double()))
}

///|
/// Composites height fog over a linear RGB scene radiance value.
pub fn HeightFog::apply(
  self : HeightFog,
  scene_color : @moonmath.Vec3,
  distance : Float,
  world_y : Float,
) -> @moonmath.Vec3 {
  let t = self.transmittance(distance, world_y)
  let inv = 1.0F - t
  scene_color.scale(t) + self.inscatter_color.scale(inv)
}

///|
/// Camera-aligned 3D Froxel grid descriptor for volumetric fog integration.
#derive(Eq, @debug.Debug)
pub(all) struct FroxelGrid {
  width : Int32
  height : Int32
  depth : Int32
  near : Float
  far : Float
}

///|
/// Creates a froxel grid with safe positive dimensions and depth range.
pub fn FroxelGrid::new(
  width~ : Int32 = 160,
  height~ : Int32 = 90,
  depth~ : Int32 = 64,
  near~ : Float = 0.5F,
  far~ : Float = 128.0F,
) -> FroxelGrid {
  let safe_near = if near > 0.01F { near } else { 0.01F }
  let safe_far = if far > safe_near { far } else { safe_near + 10.0F }
  {
    width: if width < 1 {
      1
    } else {
      width
    },
    height: if height < 1 {
      1
    } else {
      height
    },
    depth: if depth < 1 {
      1
    } else {
      depth
    },
    near: safe_near,
    far: safe_far,
  }
}

///|
/// Exponential slice depth in view space for slice index `z` in `0..depth`.
pub fn FroxelGrid::slice_depth(self : FroxelGrid, z : Int32) -> Float {
  let clamped = if z < 0 { 0 } else if z > self.depth { self.depth } else { z }
  let p = clamped.to_double() / self.depth.to_double()
  let ratio = (self.far / self.near).to_double()
  self.near * Float::from_double(@math.pow(ratio, p))
}

///|
/// Flattened froxel buffer index for `(x, y, z)`.
pub fn FroxelGrid::cell_index(
  self : FroxelGrid,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Int32 {
  let cx = if x < 0 { 0 } else if x >= self.width { self.width - 1 } else { x }
  let cy = if y < 0 {
    0
  } else if y >= self.height {
    self.height - 1
  } else {
    y
  }
  let cz = if z < 0 { 0 } else if z >= self.depth { self.depth - 1 } else { z }
  (cz * self.height + cy) * self.width + cx
}
