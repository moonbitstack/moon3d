///|
/// The CPU framebuffer the studio rasterises into and the palette the pages
/// switch between for their two themes.

///|
priv struct FrameBuffer {
  mut width : Int32
  mut height : Int32
  mut color : FixedArray[Byte]
  mut depth : FixedArray[Float]
  // Per-vertex scratch reused across every mesh and frame.
  mut vclip : FixedArray[Float]
  mut vcol : FixedArray[Float]
  mut vscl : FixedArray[Float]
  mut vnorm : FixedArray[Float]
}

///|
fn FrameBuffer::new(width : Int32, height : Int32) -> FrameBuffer {
  let n = width * height
  {
    width,
    height,
    color: FixedArray::make(n * 4, b'\x00'),
    depth: FixedArray::make(n, 1.0F),
    vclip: FixedArray::make(0, 0.0F),
    vcol: FixedArray::make(0, 0.0F),
    vscl: FixedArray::make(0, 0.0F),
    vnorm: FixedArray::make(0, 0.0F),
  }
}

///|
fn FrameBuffer::resize(
  self : FrameBuffer,
  width : Int32,
  height : Int32,
) -> Unit {
  let w = if width < 8 { 8 } else { width }
  let h = if height < 8 { 8 } else { height }
  if self.width != w || self.height != h {
    self.width = w
    self.height = h
    self.color = FixedArray::make(w * h * 4, b'\x00')
    self.depth = FixedArray::make(w * h, 1.0F)
  }
}

///|
/// Grow the shared per-vertex buffers to at least `n` vertices.
fn FrameBuffer::ensure_vertices(self : FrameBuffer, n : Int32) -> Unit {
  if self.vclip.length() < n * 4 {
    let size = if n > 256 { n * 2 } else { 512 }
    self.vclip = FixedArray::make(size * 4, 0.0F)
    self.vcol = FixedArray::make(size * 3, 0.0F)
    self.vscl = FixedArray::make(size * 4, 0.0F)
    self.vnorm = FixedArray::make(size * 3, 0.0F)
  }
}

///|
priv struct Palette {
  top : (Int32, Int32, Int32)
  horizon : (Int32, Int32, Int32)
  bottom : (Int32, Int32, Int32)
  fog : (Int32, Int32, Int32)
}

///|
fn palette(dark : Bool) -> Palette {
  if dark {
    {
      top: (6, 8, 15),
      horizon: (17, 23, 39),
      bottom: (7, 9, 15),
      fog: (17, 23, 39),
    }
  } else {
    {
      top: (240, 233, 219),
      horizon: (219, 208, 188),
      bottom: (198, 183, 158),
      fog: (219, 208, 188),
    }
  }
}

///|
fn lerp_i(a : Int32, b : Int32, t : Float) -> Int32 {
  (Float::from_int(a) + (Float::from_int(b) - Float::from_int(a)) * t).to_int()
}

///|
/// Paint the studio backdrop: a vertical dusk gradient with a soft horizon.
fn clear_backdrop(fb : FrameBuffer, pal : Palette) -> Unit {
  let w = fb.width
  let h = fb.height
  let inv_h = 1.0F / Float::from_int(h)
  for py in 0..<h {
    let t = Float::from_int(py) * inv_h
    let (r, g, b) = if t < 0.58F {
      let k = t / 0.58F
      (
        lerp_i(pal.top.0, pal.horizon.0, k),
        lerp_i(pal.top.1, pal.horizon.1, k),
        lerp_i(pal.top.2, pal.horizon.2, k),
      )
    } else {
      let k = (t - 0.58F) / 0.42F
      (
        lerp_i(pal.horizon.0, pal.bottom.0, k),
        lerp_i(pal.horizon.1, pal.bottom.1, k),
        lerp_i(pal.horizon.2, pal.bottom.2, k),
      )
    }
    let rb = r.to_byte()
    let gb = g.to_byte()
    let bb = b.to_byte()
    let base = py * w * 4
    let dbase = py * w
    for px in 0..<w {
      let i = base + px * 4
      fb.color.unsafe_set(i, rb)
      fb.color.unsafe_set(i + 1, gb)
      fb.color.unsafe_set(i + 2, bb)
      fb.color.unsafe_set(i + 3, b'\xff')
      fb.depth.unsafe_set(dbase + px, 1.0F)
    }
  }
}

///|
/// The post-processing settings the pages can drive.
priv struct PostConfig {
  mut bloom : Float
  mut exposure : Float
  mut tonemap : Int32
  mut fxaa : Bool
}

///|
fn PostConfig::new() -> PostConfig {
  { bloom: 0.0F, exposure: 1.4F, tonemap: 1, fxaa: false, }
}

///|
/// JavaScript turns the framebuffer's byte array into a Uint8Array in one
/// native call instead of the checked scalar copy of `Bytes::from_array`.
#cfg(target="js")
extern "js" fn bytes_of_bytes_array(arr : FixedArray[Byte]) -> Bytes =
  #| (a) => Uint8Array.from(a)

///|
#cfg(not(target="js"))
fn bytes_of_bytes_array(arr : FixedArray[Byte]) -> Bytes {
  Bytes::from_array(arr)
}

///|
/// Build the ordered `PostStack` from the live settings and run it over the
/// framebuffer, exactly as `Renderer3D::readback_rgba` does.
fn apply_post(fb : FrameBuffer, cfg : PostConfig) -> Bytes {
  let raw = bytes_of_bytes_array(fb.color)
  let stack = @post.PostStack::new()
  if cfg.bloom > 0.004F {
    stack.push(@post.BloomPass::new(threshold=0.62F, intensity=cfg.bloom))
  }
  let op = if cfg.tonemap == 0 {
    @post.ToneMapOperator::Reinhard
  } else {
    @post.ToneMapOperator::AcesFilmic
  }
  stack.push(@post.ToneMapPass::new(operator=op, exposure=cfg.exposure))
  if cfg.fxaa {
    stack.push(@post.FxaaPass::new(edge_threshold=0.12F))
  }
  stack.run(fb.width, fb.height, raw)
}
