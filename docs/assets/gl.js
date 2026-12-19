// WebGL2 presentation for the moon3d studio.
//
// The MoonBit engine still owns the scene graph, camera, lights, material
// evaluation, cascaded shadow map and post settings: `m3d_gl_frame` hands over
// the world-space triangle list with pre-shaded colours. This module only
// rasterises it on the GPU, applies the shadow lookup and runs the post
// passes (bloom, tone map, FXAA) at full canvas resolution so the stage stays
// sharp and smooth on every screen density.

const VS_FULL = `#version 300 es
precision highp float;
out vec2 vUv;
void main() {
  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)) * 2.0 - 1.0;
  vUv = p * 0.5 + 0.5;
  gl_Position = vec4(p, 0.0, 1.0);
}`;

const FS_BG = `#version 300 es
precision highp float;
uniform vec3 uTop, uHorizon, uBottom;
uniform float uHeight;
out vec4 o;
void main() {
  vec2 uv = vec2(gl_FragCoord.x / max(uHeight * 1.6, 1.0), gl_FragCoord.y / uHeight);
  float t = 1.0 - uv.y;
  vec3 c;
  if (t < 0.56) c = mix(uTop, uHorizon, smoothstep(0.0, 0.56, t));
  else c = mix(uHorizon, uBottom, smoothstep(0.56, 1.0, t));
  float halo = exp(-dot(vec2(uv.x - 0.62, uv.y - 0.44) * vec2(1.4, 2.1), vec2(uv.x - 0.62, uv.y - 0.44) * vec2(1.4, 2.1)));
  c += (uHorizon - uTop) * 0.42 * halo;
  o = vec4(c / 255.0, 1.0);
}`;

const VS_SCENE = `#version 300 es
precision highp float;
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aColor;
layout(location = 2) in vec3 aNormal;
uniform mat4 uViewProj;
out vec3 vPos;
out vec3 vColor;
out vec3 vNormal;
void main() {
  vPos = aPos;
  vColor = aColor;
  vNormal = aNormal;
  gl_Position = uViewProj * vec4(aPos, 1.0);
}`;

const FS_SCENE = `#version 300 es
precision highp float;
in vec3 vPos;
in vec3 vColor;
in vec3 vNormal;
uniform mat4 uShadowVP;
uniform sampler2D uShadow;
uniform float uShadowSize;
uniform vec3 uCamPos;
uniform vec3 uFogColor;
out vec4 o;
void main() {
  // Smooth per-fragment normal & view vectors for crisp rim light + micro-specular
  // layered over MoonBit's evaluated vertex material colour.
  vec3 N = normalize(vNormal);
  vec3 V = normalize(uCamPos - vPos);
  vec3 L = normalize(vec3(0.46, 1.0, 0.52));
  vec3 H = normalize(L + V);
  float spec = pow(max(dot(N, H), 0.0), 42.0) * 0.24;
  float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.2);
  vec3 rimCol = mix(uFogColor / 255.0, vec3(0.96, 0.72, 0.36), 0.42);

  // Soft 16-tap Poisson PCF shadow lookup to eliminate blocky shadow bands.
  vec4 sp = uShadowVP * vec4(vPos + N * 0.09, 1.0);
  float lit = 1.0;
  if (sp.w > 0.0001) {
    float n = uShadowSize;
    vec2 uv = vec2(sp.x / sp.w * 0.5 + 0.5, 0.5 - sp.y / sp.w * 0.5);
    float d = sp.z / sp.w - 0.0028;
    if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
      float texel = 1.65 / max(n, 1.0);
      vec2 taps[8] = vec2[8](
        vec2(-0.707, -0.707), vec2(0.707, -0.707),
        vec2(-0.707,  0.707), vec2(0.707,  0.707),
        vec2(-1.0, 0.0), vec2(1.0, 0.0),
        vec2(0.0, -1.0), vec2(0.0, 1.0)
      );
      float acc = 0.0;
      for (int i = 0; i < 8; i++) {
        vec2 p1 = clamp(uv + taps[i] * texel, 0.0, 1.0);
        vec2 p2 = clamp(uv + taps[i] * texel * 0.48, 0.0, 1.0);
        float md1 = texelFetch(uShadow, ivec2(p1 * n), 0).r;
        float md2 = texelFetch(uShadow, ivec2(p2 * n), 0).r;
        acc += (d <= md1 ? 1.0 : 0.0) + (d <= md2 ? 1.0 : 0.0);
      }
      lit = acc / 16.0;
    }
  }
  float k = 0.30 + 0.70 * lit;
  vec3 c = vColor * (k / 255.0) + vec3(spec * (0.45 + 0.55 * lit)) + rimCol * (fresnel * 0.24);
  float vlen = distance(vPos, uCamPos);
  if (vlen > 17.0) {
    float ft = clamp((vlen - 17.0) * (1.0 / 38.0), 0.0, 0.74);
    c = mix(c, uFogColor / 255.0, ft);
  }
  o = vec4(clamp(c, 0.0, 1.0), 1.0);
}`;

const FS_BRIGHT = `#version 300 es
precision highp float;
uniform sampler2D uScene;
uniform float uThreshold;
out vec4 o;
void main() {
  vec3 c = texelFetch(uScene, ivec2(gl_FragCoord.xy), 0).rgb;
  float lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
  vec3 b = vec3(0.0);
  if (lum > uThreshold) {
    float scale = (lum - uThreshold) / (1.0 - uThreshold + 1.0e-4);
    b = c * scale;
  }
  o = vec4(b, 1.0);
}`;

const FS_BLOOM = `#version 300 es
precision highp float;
uniform sampler2D uBright;
uniform sampler2D uScene;
uniform float uIntensity;
uniform ivec2 uSize;
out vec4 o;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  vec3 sum = vec3(0.0);
  float wsum = 0.0;
  for (int dy = -2; dy <= 2; dy++) {
    int ny = clamp(p.y + dy * 2, 0, uSize.y - 1);
    float wy = 3.0 - abs(float(dy));
    for (int dx = -2; dx <= 2; dx++) {
      int nx = clamp(p.x + dx * 2, 0, uSize.x - 1);
      float w = wy * (3.0 - abs(float(dx)));
      sum += texelFetch(uBright, ivec2(nx, ny), 0).rgb * w;
      wsum += w;
    }
  }
  vec3 base = texelFetch(uScene, p, 0).rgb;
  o = vec4(clamp(base + sum * (uIntensity / max(wsum, 1.0)), 0.0, 1.0), 1.0);
}`;

const FS_TONE = `#version 300 es
precision highp float;
uniform sampler2D uSrc;
uniform float uExposure;
uniform int uOp;
out vec4 o;
vec3 tone(vec3 x) {
  x *= uExposure;
  if (uOp == 0) return clamp(x / (1.0 + x), 0.0, 1.0);
  vec3 num = x * (2.51 * x + 0.03);
  vec3 den = x * (2.43 * x + 0.59) + 0.14;
  return clamp(num / den, 0.0, 1.0);
}
void main() {
  vec3 c = texelFetch(uSrc, ivec2(gl_FragCoord.xy), 0).rgb;
  o = vec4(tone(c), 1.0);
}`;

const FS_COPY = `#version 300 es
precision highp float;
uniform sampler2D uSrc;
out vec4 o;
void main() {
  o = texelFetch(uSrc, ivec2(gl_FragCoord.xy), 0);
}`;

const FS_FXAA = `#version 300 es
precision highp float;
uniform sampler2D uSrc;
uniform ivec2 uSize;
uniform float uThreshold;
out vec4 o;
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  if (p.x < 1 || p.y < 1 || p.x >= uSize.x - 1 || p.y >= uSize.y - 1) {
    o = texelFetch(uSrc, p, 0);
    return;
  }
  vec3 c = texelFetch(uSrc, p, 0).rgb;
  vec3 n = texelFetch(uSrc, p + ivec2(0, -1), 0).rgb;
  vec3 s = texelFetch(uSrc, p + ivec2(0, 1), 0).rgb;
  vec3 w = texelFetch(uSrc, p + ivec2(-1, 0), 0).rgb;
  vec3 e = texelFetch(uSrc, p + ivec2(1, 0), 0).rgb;
  float lc = lum(c), ln = lum(n), ls = lum(s), lw = lum(w), le = lum(e);
  float lmin = min(lc, min(ln, min(ls, min(lw, le))));
  float lmax = max(lc, max(ln, max(ls, max(lw, le))));
  if (lmax - lmin > uThreshold) {
    o = vec4((c * 2.0 + n + s + w + e) / 6.0, 1.0);
  } else {
    o = vec4(c, 1.0);
  }
}`;

export function createGLRenderer(canvas) {
  let gl = canvas.getContext('webgl2', {
    alpha: false, depth: false, stencil: false, antialias: false,
    premultipliedAlpha: false, preserveDrawingBuffer: false,
    powerPreference: 'high-performance',
  });
  if (!gl) return null;

  function compile(type, src) {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
      console.warn('moon3d gl shader', gl.getShaderInfoLog(sh));
      gl.deleteShader(sh);
      return null;
    }
    return sh;
  }
  function program(vsSrc, fsSrc, uniforms) {
    const vs = compile(gl.VERTEX_SHADER, vsSrc);
    const fs = compile(gl.FRAGMENT_SHADER, fsSrc);
    if (!vs || !fs) return null;
    const p = gl.createProgram();
    gl.attachShader(p, vs); gl.attachShader(p, fs);
    gl.linkProgram(p);
    gl.deleteShader(vs); gl.deleteShader(fs);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) {
      console.warn('moon3d gl link', gl.getProgramInfoLog(p));
      return null;
    }
    const u = {};
    for (const name of uniforms || []) u[name] = gl.getUniformLocation(p, name);
    return { p, u };
  }

  const pgBg = program(VS_FULL, FS_BG, ['uTop', 'uHorizon', 'uBottom', 'uHeight']);
  const pgScene = program(VS_SCENE, FS_SCENE, ['uViewProj', 'uShadowVP', 'uShadow', 'uShadowSize', 'uCamPos', 'uFogColor']);
  const pgBright = program(VS_FULL, FS_BRIGHT, ['uScene', 'uThreshold']);
  const pgBloom = program(VS_FULL, FS_BLOOM, ['uBright', 'uScene', 'uIntensity', 'uSize']);
  const pgTone = program(VS_FULL, FS_TONE, ['uSrc', 'uExposure', 'uOp']);
  const pgCopy = program(VS_FULL, FS_COPY, ['uSrc']);
  const pgFxaa = program(VS_FULL, FS_FXAA, ['uSrc', 'uSize', 'uThreshold']);
  if (!pgBg || !pgScene || !pgBright || !pgBloom || !pgTone || !pgCopy || !pgFxaa) return null;

  const floatFbo = !!gl.getExtension('EXT_color_buffer_float');
  const fsVao = gl.createVertexArray();
  const sceneVao = gl.createVertexArray();
  const vbo = gl.createBuffer();
  gl.bindVertexArray(sceneVao);
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.enableVertexAttribArray(0);
  gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 36, 0);
  gl.enableVertexAttribArray(1);
  gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 36, 12);
  gl.enableVertexAttribArray(2);
  gl.vertexAttribPointer(2, 3, gl.FLOAT, false, 36, 24);
  gl.bindVertexArray(null);

  let W = 0, H = 0;
  let ms = null, sceneT = null, brightT = null, bloomT = null, ldrT = null;
  let shadowTex = null, shadowEpoch = -1, shadowSize = 0;
  let vertexF32 = null;
  let post = { bloom: 0, exposure: 1.5, tonemap: 1, fxaa: false };
  let palette = new Float32Array([6, 8, 15, 17, 23, 39, 7, 9, 15, 17, 23, 39]);

  function makeTexture(w, h, f16) {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    const internal = f16 ? gl.RGBA16F : gl.RGBA8;
    const type = f16 ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE;
    gl.texImage2D(gl.TEXTURE_2D, 0, internal, w, h, 0, gl.RGBA, type, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return tex;
  }
  function makeTarget(w, h, f16, withDepth) {
    const tex = makeTexture(w, h, f16);
    const fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    let depth = null;
    if (withDepth) {
      depth = gl.createRenderbuffer();
      gl.bindRenderbuffer(gl.RENDERBUFFER, depth);
      gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h);
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth);
    }
    const ok = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    if (!ok) {
      gl.deleteFramebuffer(fbo); gl.deleteTexture(tex);
      if (depth) gl.deleteRenderbuffer(depth);
      return null;
    }
    return { fbo, tex, depth, w, h, f16 };
  }
  function freeTarget(t) {
    if (!t) return;
    gl.deleteFramebuffer(t.fbo);
    gl.deleteTexture(t.tex);
    if (t.depth) gl.deleteRenderbuffer(t.depth);
  }
  function makeMS(w, h, samples) {
    const fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    const color = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, color);
    gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.RGBA8, w, h);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, color);
    const depth = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, depth);
    gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.DEPTH_COMPONENT24, w, h);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth);
    const ok = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    if (!ok) {
      gl.deleteFramebuffer(fbo); gl.deleteRenderbuffer(color); gl.deleteRenderbuffer(depth);
      return null;
    }
    return { fbo, color, depth, w, h };
  }
  function freeMS(t) {
    if (!t) return;
    gl.deleteFramebuffer(t.fbo); gl.deleteRenderbuffer(t.color); gl.deleteRenderbuffer(t.depth);
  }
  function buildTargets() {
    freeMS(ms); freeTarget(sceneT); freeTarget(brightT); freeTarget(bloomT); freeTarget(ldrT);
    const maxSamples = gl.getParameter(gl.MAX_SAMPLES) || 0;
    ms = maxSamples >= 2 ? makeMS(W, H, Math.min(4, maxSamples)) : null;
    sceneT = makeTarget(W, H, false, !ms);
    const f16 = floatFbo;
    brightT = f16 ? makeTarget(W, H, true, false) : makeTarget(W, H, false, false);
    bloomT = f16 ? makeTarget(W, H, true, false) : makeTarget(W, H, false, false);
    ldrT = makeTarget(W, H, false, false);
    if (!sceneT || !brightT || !bloomT || !ldrT) {
      // Drop to the CPU rasteriser if the driver refuses our attachments.
      ms = null; sceneT = brightT = bloomT = ldrT = null;
    }
  }

  function drawFS() {
    gl.bindVertexArray(fsVao);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  function bindTex(unit, tex) {
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D, tex);
  }

  function resize(cssW, cssH) {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const maxPix = 4.2e6;
    let scale = dpr;
    const cssPix = Math.max(1, cssW * cssH);
    if (cssPix * scale * scale > maxPix) scale = Math.sqrt(maxPix / cssPix);
    const w = Math.max(8, Math.round(cssW * scale));
    const h = Math.max(8, Math.round(cssH * scale));
    if (w === W && h === H) return;
    W = w; H = h;
    canvas.width = W; canvas.height = H;
    buildTargets();
  }

  function setPost(next) {
    post = { ...next };
  }
  function setPalette(arr) {
    if (!arr || arr.length < 12) return;
    palette = Float32Array.from(arr.slice(0, 12));
  }

  function render(M, dt) {
    if (!W || !H) resize(window.innerWidth, window.innerHeight);
    if (!W || !H || !sceneT) return false;
    const packed = M.m3d_gl_frame(dt);
    const tris = M.m3d_gl_tri_count();
    // MoonBit hands back an Array[Float] wrapper { buf, len }; reuse one
    // Float32Array so the per-frame upload is a native copy, not a rebuild.
    const vbuf = packed && packed.buf ? packed.buf : packed;
    const vlen = packed && packed.len != null ? packed.len : (vbuf ? vbuf.length : 0);
    const epoch = M.m3d_gl_shadow_epoch();
    if (epoch !== shadowEpoch || !shadowTex) {
      const size = M.m3d_gl_shadow_size();
      if (!shadowTex) shadowTex = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, shadowTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.R32F, size, size, 0, gl.RED, gl.FLOAT,
        new Float32Array(M.m3d_gl_shadow_depth()));
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      shadowSize = size; shadowEpoch = epoch;
    }
    const vp = new Float32Array(M.m3d_gl_view_proj());
    const sm = new Float32Array(M.m3d_gl_shadow_matrix());
    const camPos = new Float32Array(M.m3d_gl_camera_pos());

    /* scene into the multisampled target */
    gl.bindFramebuffer(gl.FRAMEBUFFER, ms ? ms.fbo : sceneT.fbo);
    gl.viewport(0, 0, W, H);
    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.depthMask(false);
    gl.disable(gl.SCISSOR_TEST);
    gl.useProgram(pgBg.p);
    gl.uniform3f(pgBg.u.uTop, palette[0], palette[1], palette[2]);
    gl.uniform3f(pgBg.u.uHorizon, palette[3], palette[4], palette[5]);
    gl.uniform3f(pgBg.u.uBottom, palette[6], palette[7], palette[8]);
    gl.uniform1f(pgBg.u.uHeight, H);
    drawFS();

    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    if (tris > 0 && vbuf && vlen >= tris * 27) {
      if (!vertexF32 || vertexF32.length < vbuf.length) {
        vertexF32 = new Float32Array(vbuf.length);
      }
      vertexF32.set(vbuf);
      gl.bindVertexArray(sceneVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
      gl.bufferData(gl.ARRAY_BUFFER, vertexF32.subarray(0, tris * 27), gl.DYNAMIC_DRAW);
      gl.useProgram(pgScene.p);
      gl.uniformMatrix4fv(pgScene.u.uViewProj, false, vp);
      gl.uniformMatrix4fv(pgScene.u.uShadowVP, false, sm);
      gl.uniform1f(pgScene.u.uShadowSize, shadowSize);
      gl.uniform3f(pgScene.u.uCamPos, camPos[0], camPos[1], camPos[2]);
      gl.uniform3f(pgScene.u.uFogColor, palette[9], palette[10], palette[11]);
      bindTex(0, shadowTex);
      gl.uniform1i(pgScene.u.uShadow, 0);
      gl.drawArrays(gl.TRIANGLES, 0, tris * 3);
    }
    if (ms) {
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, ms.fbo);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, sceneT.fbo);
      gl.blitFramebuffer(0, 0, W, H, 0, 0, W, H, gl.COLOR_BUFFER_BIT, gl.NEAREST);
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    }
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);

    /* post: bright -> box bloom -> tone map */
    let src = sceneT.tex;
    if (post.bloom > 0.004) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, brightT.fbo);
      gl.viewport(0, 0, W, H);
      gl.useProgram(pgBright.p);
      bindTex(0, sceneT.tex);
      gl.uniform1i(pgBright.u.uScene, 0);
      gl.uniform1f(pgBright.u.uThreshold, 0.62);
      drawFS();

      gl.bindFramebuffer(gl.FRAMEBUFFER, bloomT.fbo);
      gl.useProgram(pgBloom.p);
      bindTex(0, brightT.tex);
      bindTex(1, sceneT.tex);
      gl.uniform1i(pgBloom.u.uBright, 0);
      gl.uniform1i(pgBloom.u.uScene, 1);
      gl.uniform1f(pgBloom.u.uIntensity, post.bloom);
      gl.uniform2i(pgBloom.u.uSize, W, H);
      drawFS();
      src = bloomT.tex;
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, ldrT.fbo);
    gl.viewport(0, 0, W, H);
    gl.useProgram(pgTone.p);
    bindTex(0, src);
    gl.uniform1i(pgTone.u.uSrc, 0);
    gl.uniform1f(pgTone.u.uExposure, post.exposure);
    gl.uniform1i(pgTone.u.uOp, post.tonemap === 0 ? 0 : 1);
    drawFS();

    /* present: FXAA or straight copy to the canvas */
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, W, H);
    bindTex(0, ldrT.tex);
    if (post.fxaa) {
      gl.useProgram(pgFxaa.p);
      gl.uniform1i(pgFxaa.u.uSrc, 0);
      gl.uniform2i(pgFxaa.u.uSize, W, H);
      gl.uniform1f(pgFxaa.u.uThreshold, 0.12);
      drawFS();
    } else {
      gl.useProgram(pgCopy.p);
      gl.uniform1i(pgCopy.u.uSrc, 0);
      drawFS();
    }
    return true;
  }

  return { resize, setPost, setPalette, render };
}
