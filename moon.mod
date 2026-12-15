name = "moonbitstack/moon3d"

version = "0.0.2"

readme = "README.md"

repository = "https://github.com/moonbitstack/moon3d"

license = "Apache-2.0"

keywords = [
  "3d",
  "graphics",
  "pbr",
  "toon",
  "scene",
  "camera",
  "lighting",
  "shadows",
  "post-processing",
  "gltf",
  "wgpu",
  "vulkan",
  "renderer",
]

description = "3D scene graph, camera, PBR/toon materials, cascaded lights, post-processing and GPU renderer for MoonBit."

source = "src"

import {
  "moonbitstack/moonimage@0.3.0",
  "moonbitstack/moonmath@0.4.0",
  "moonbitstack/moonnaga@0.1.1",
  "moonbitstack/moonrgba@0.2.3",
  "moonbitstack/moonsurf@0.1.1",
  "moonbitstack/moonwgpu@0.1.2",
  "moonbitstack/moongltf@0.0.1",
}
