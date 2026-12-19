// moon3d studio runtime: theme, language, the live 3D stage and shared input rules.

import { createGLRenderer } from './gl.js';

const THEME_KEY = 'm3d.theme';
const TZ_KEY = 'm3d.tz';
const LANG_KEY = 'm3d.lang';

const I18N = {
  en: {
    theme: 'Lighting',
    themeHint: 'Follows the system until you pick one. Scheduled uses 07:00–19:00 local time.',
    system: 'System',
    light: 'Daylight',
    dark: 'Night',
    scheduled: 'Scheduled',
    timezone: 'Time zone',
    themeBtn: 'Lighting',
    langBtn: '中文',
    copy: 'Copy',
    copied: 'Copied',
    scroll: 'Scroll to travel',
    pick: 'Click a form to pick it through the BVH',
  },
  zh: {
    theme: '光影主题',
    themeHint: '未手动选择前跟随系统；计划模式按当地时间 07:00–19:00 为日光。',
    system: '跟随系统',
    light: '日光',
    dark: '夜场',
    scheduled: '计划时段',
    timezone: '时区',
    themeBtn: '光影',
    langBtn: 'EN',
    copy: '复制',
    copied: '已复制',
    scroll: '滚动穿行',
    pick: '点击任意形体，经 BVH 拾取',
  },
};

function stored(key, fallback) {
  try { return sessionStorage.getItem(key) ?? fallback; } catch { return fallback; }
}
function store(key, value) {
  try { sessionStorage.setItem(key, value); } catch { /* private mode */ }
}

let lang = stored(LANG_KEY, null) || ((((navigator.languages && navigator.languages[0]) || navigator.language || 'en').toLowerCase().startsWith('zh')) ? 'zh' : 'en');
let themePref = stored(THEME_KEY, 'system');
// A reload returns to following the system; moving between pages keeps the chosen theme.
try {
  const nav = performance.getEntriesByType('navigation')[0];
  if (nav && nav.type === 'reload') {
    sessionStorage.removeItem(THEME_KEY);
    themePref = 'system';
  }
} catch { /* ignore */ }
let tz = stored(TZ_KEY, '') || (Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC');
let dark = true;
let engine = null;

function t(key) { return (I18N[lang] && I18N[lang][key]) || I18N.en[key]; }

function resolveDark() {
  if (themePref === 'light') return false;
  if (themePref === 'dark') return true;
  if (themePref === 'scheduled') {
    try {
      const fmt = new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', hour12: false });
      const hour = parseInt(fmt.format(new Date()), 10);
      return !(hour >= 7 && hour < 19);
    } catch { return false; }
  }
  return window.matchMedia('(prefers-color-scheme: dark)').matches;
}

function refreshThemeButton() {
  const b = document.getElementById('theme-btn');
  if (b) b.querySelector('span').textContent = t('themeBtn');
  const l = document.getElementById('lang-btn');
  if (l) l.querySelector('b').textContent = t('langBtn');
  const hint = document.getElementById('scroll-hint');
  if (hint) hint.textContent = t('scroll');
}

function applyTheme() {
  dark = resolveDark();
  document.documentElement.dataset.theme = dark ? 'dark' : 'light';
  document.documentElement.dataset.themePref = themePref;
  if (engine && engine.setTheme) engine.setTheme(dark);
  document.querySelectorAll('.theme-opts button').forEach(b => b.classList.toggle('on', b.dataset.themePref === themePref));
  refreshThemeButton();
}

function applyLang(next) {
  lang = next;
  try { sessionStorage.setItem(LANG_KEY, lang); } catch { /* ignore */ }
  document.documentElement.lang = lang === 'zh' ? 'zh-CN' : 'en';
  document.querySelectorAll('[data-zh]').forEach(el => {
    if (!el.dataset.enHtml) el.dataset.enHtml = el.innerHTML;
    el.innerHTML = lang === 'zh' ? el.dataset.zh : el.dataset.enHtml;
  });
  document.querySelectorAll('[data-zh-attr]').forEach(el => {
    const [attr, en, zh] = el.dataset.zhAttr.split('|');
    if (!el.dataset['en_' + attr]) el.dataset['en_' + attr] = el.getAttribute(attr) || en;
    el.setAttribute(attr, lang === 'zh' ? zh : el.dataset['en_' + attr]);
  });
  const body = document.body;
  if (body && body.dataset.zhTitle) {
    if (!body.dataset.enTitle) body.dataset.enTitle = document.title;
    document.title = lang === 'zh' ? body.dataset.zhTitle : body.dataset.enTitle;
  }
  refreshThemeButton();
  // Re-label the generated theme panel.
  const panel = document.querySelector('.theme-panel');
  if (panel) {
    panel.querySelector('h4').textContent = t('theme');
    panel.querySelectorAll('.theme-opts button').forEach(b => b.textContent = t(b.dataset.themePref));
    panel.querySelector('label[for="tz-select"]').textContent = t('timezone');
    panel.querySelector('.hint').textContent = t('themeHint');
  }
  document.dispatchEvent(new CustomEvent('m3d:lang', { detail: { lang } }));
}

function buildThemePanel() {
  if (document.querySelector('.theme-panel')) return;
  const panel = document.createElement('div');
  panel.className = 'theme-panel';
  panel.setAttribute('role', 'dialog');
  panel.setAttribute('aria-label', 'Lighting');
  panel.innerHTML = `
    <h4>${t('theme')}</h4>
    <div class="theme-opts">
      <button type="button" data-theme-pref="system">${t('system')}</button>
      <button type="button" data-theme-pref="light">${t('light')}</button>
      <button type="button" data-theme-pref="dark">${t('dark')}</button>
      <button type="button" data-theme-pref="scheduled">${t('scheduled')}</button>
    </div>
    <label for="tz-select">${t('timezone')}</label>
    <select id="tz-select"></select>
    <p class="hint">${t('themeHint')}</p>`;
  document.body.appendChild(panel);
  const sel = panel.querySelector('#tz-select');
  let zones = [];
  try { zones = Intl.supportedValuesOf('timeZone'); } catch { zones = []; }
  if (!zones.includes(tz)) zones = [tz, ...zones];
  const frag = document.createDocumentFragment();
  zones.forEach(z => { const o = document.createElement('option'); o.value = z; o.textContent = z.replace(/_/g, ' '); frag.appendChild(o); });
  sel.appendChild(frag);
  sel.value = tz;
  sel.addEventListener('change', () => {
    tz = sel.value;
    try { sessionStorage.setItem(TZ_KEY, tz); } catch { /* ignore */ }
    applyTheme();
  });
  panel.querySelectorAll('.theme-opts button').forEach(btn => btn.addEventListener('click', () => {
    themePref = btn.dataset.themePref;
    try { sessionStorage.setItem(THEME_KEY, themePref); } catch { /* ignore */ }
    applyTheme();
  }));
  const btn = document.getElementById('theme-btn');
  if (btn) btn.addEventListener('click', (e) => { e.stopPropagation(); panel.classList.toggle('open'); });
  document.addEventListener('click', (e) => {
    if (!panel.classList.contains('open')) return;
    if (panel.contains(e.target)) return;
    panel.classList.remove('open');
  });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') panel.classList.remove('open'); });
}

/* ---------- shared protections ---------- */
function installInputRules() {
  document.addEventListener('dragstart', (e) => e.preventDefault());
  document.addEventListener('keydown', (e) => {
    if (!(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== 'a') return;
    const el = e.target;
    const tag = el && el.tagName ? el.tagName : '';
    if (tag === 'INPUT' || tag === 'TEXTAREA' || (el && el.isContentEditable)) return;
    e.preventDefault();
    const sel = window.getSelection();
    if (!sel) return;
    let node = sel.anchorNode;
    let pre = null;
    while (node && node !== document.body) {
      if (node.nodeType === 1 && (node.tagName === 'PRE' || node.tagName === 'CODE')) { pre = node.tagName === 'PRE' ? node : node.closest('pre'); break; }
      node = node.parentNode;
    }
    if (pre) {
      const range = document.createRange();
      range.selectNodeContents(pre);
      sel.removeAllRanges();
      sel.addRange(range);
    } else {
      sel.removeAllRanges();
    }
  });
  // Scrollbar reveal: hidden at the top, visible once the page moves.
  const mark = () => {
    const atTop = window.scrollY <= 0;
    document.documentElement.classList.toggle('at-top', atTop);
    const hint = document.getElementById('scroll-hint');
    if (hint) hint.classList.toggle('hide', window.scrollY > 80);
  };
  window.addEventListener('scroll', mark, { passive: true });
  mark();
}

function initRanges(root = document) {
  root.querySelectorAll('input[type="range"]').forEach(input => {
    const paint = () => {
      const min = parseFloat(input.min || '0');
      const max = parseFloat(input.max || '100');
      const val = parseFloat(input.value || '0');
      input.style.setProperty('--fill', ((val - min) / (max - min) * 100).toFixed(1) + '%');
    };
    input.addEventListener('input', paint);
    paint();
  });
}

function initCopyButtons(root = document) {
  root.querySelectorAll('.copy').forEach(btn => {
    btn.addEventListener('click', async () => {
      const pre = btn.closest('.code')?.querySelector('pre');
      if (!pre) return;
      const text = pre.textContent;
      try {
        if (navigator.clipboard && navigator.clipboard.writeText) await navigator.clipboard.writeText(text);
        else {
          const ta = document.createElement('textarea');
          ta.value = text; ta.style.position = 'fixed'; ta.style.opacity = '0';
          document.body.appendChild(ta); ta.select(); document.execCommand('copy'); ta.remove();
        }
        const old = btn.textContent;
        btn.textContent = t('copied');
        setTimeout(() => { btn.textContent = old === t('copied') ? t('copy') : old; }, 1300);
      } catch { /* clipboard unavailable */ }
    });
  });
}

/* ---------- the 3D stage ---------- */
async function boot(opts = {}) {
  let canvas = document.getElementById('stage');
  if (!canvas) return null;
  let rawM;
  try {
    rawM = await import('../engine/moon3d.js');
  } catch (err) {
    console.warn('moon3d engine is not built yet', err);
    return null;
  }
  // The pages call methods on `studio.M`; the wrapper lets the runtime watch
  // the two settings the GPU presentation also consumes (post and theme).
  const api = {};
  for (const k of Object.keys(rawM)) api[k] = rawM[k];
  let glr = null;
  let postCfg = {
    bloom: opts.post?.bloom ?? 0.0,
    exposure: opts.post?.exposure ?? 1.55,
    tonemap: opts.post?.tonemap ?? 1,
    fxaa: !!opts.post?.fxaa,
  };
  api.m3d_set_post = (bloom, exposure, tonemap, fxaa) => {
    postCfg = { bloom, exposure, tonemap, fxaa: !!fxaa };
    rawM.m3d_set_post(bloom, exposure, tonemap, !!fxaa);
    if (glr) glr.setPost(postCfg);
  };
  api.setTheme = (d) => {
    rawM.m3d_set_theme(d);
    if (glr) glr.setPalette(rawM.m3d_gl_palette());
  };
  api.m3d_set_theme = api.setTheme;
  engine = api;
  window.Moon3DStudio.engine = api;

  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  api.m3d_set_motion(!reduce);
  dark = resolveDark();
  document.documentElement.dataset.theme = dark ? 'dark' : 'light';
  if (opts.mode != null) api.m3d_set_mode(opts.mode);
  if (opts.station != null) api.m3d_set_station(opts.station);
  api.m3d_set_theme(dark);
  api.m3d_set_post(postCfg.bloom, postCfg.exposure, postCfg.tonemap, postCfg.fxaa);

  try {
    glr = createGLRenderer(canvas);
  } catch (err) {
    console.warn('WebGL2 stage unavailable', err);
    glr = null;
  }
  let ctx = null, off = null, offCtx = null;
  let W = 0, H = 0, image = null;
  if (glr) {
    glr.setPost(postCfg);
    glr.setPalette(rawM.m3d_gl_palette());
  } else {
    // No GPU stage: keep the in-library CPU rasteriser as the fallback.
    ctx = canvas.getContext('2d', { alpha: false });
    if (!ctx) {
      const nc = canvas.cloneNode(false);
      canvas.replaceWith(nc);
      canvas = nc;
      ctx = canvas.getContext('2d', { alpha: false });
    }
    off = document.createElement('canvas');
    offCtx = off.getContext('2d');
  }

  function resize() {
    const cw = window.innerWidth, ch = window.innerHeight;
    if (glr) {
      glr.resize(cw, ch);
      api.m3d_set_viewport(cw, ch);
      return;
    }
    const dpr = Math.min(window.devicePixelRatio || 1, 1.75);
    canvas.width = Math.round(cw * dpr);
    canvas.height = Math.round(ch * dpr);
    const scale = cw < 680 ? 1.0 : 0.82;
    W = Math.max(260, Math.min(1280, Math.round(cw * scale)));
    H = Math.max(140, Math.round(W * ch / cw));
    off.width = W; off.height = H;
    image = offCtx.createImageData(W, H);
    rawM.m3d_resize(W, H);
  }
  resize();
  let resizeTimer = 0;
  window.addEventListener('resize', () => { clearTimeout(resizeTimer); resizeTimer = setTimeout(resize, 120); });

  /* pointer orbit / pick / zoom */
  let dragging = false, lastX = 0, lastY = 0, downX = 0, downY = 0, moved = 0;
  canvas.addEventListener('pointerdown', (e) => {
    if (e.button !== 0 && e.pointerType === 'mouse') return;
    dragging = true; moved = 0;
    lastX = downX = e.clientX; lastY = downY = e.clientY;
    canvas.classList.add('dragging');
    try { canvas.setPointerCapture(e.pointerId); } catch { /* ignore */ }
  });
  canvas.addEventListener('pointermove', (e) => {
    if (!dragging) return;
    const dx = e.clientX - lastX, dy = e.clientY - lastY;
    lastX = e.clientX; lastY = e.clientY;
    moved += Math.abs(dx) + Math.abs(dy);
    api.m3d_orbit(-dx * 0.0058, dy * 0.0038);
  });
  const endDrag = (e) => {
    if (!dragging) return;
    dragging = false;
    canvas.classList.remove('dragging');
    if (moved < 6 && e.type === 'pointerup') {
      const r = canvas.getBoundingClientRect();
      const nx = ((e.clientX - r.left) / r.width) * 2 - 1;
      const ny = 1 - ((e.clientY - r.top) / r.height) * 2;
      const name = api.m3d_pick(nx, ny);
      document.querySelectorAll('[data-pick]').forEach(el => { el.textContent = name ? name : '—'; });
      if (opts.onPick) opts.onPick(name, api);
      else if (name) announce(name);
    }
  };
  canvas.addEventListener('pointerup', endDrag);
  canvas.addEventListener('pointercancel', () => { dragging = false; canvas.classList.remove('dragging'); });
  if (opts.zoom) {
    window.addEventListener('wheel', (e) => {
      if (e.ctrlKey) return;
      e.preventDefault();
      api.m3d_zoom(Math.max(-2.2, Math.min(2.2, e.deltaY * 0.0024)));
    }, { passive: false });
  }

  /* floating 3D anchor labels */
  const labelLayer = document.getElementById('worldlabels');
  const anchors = (opts.anchors || []).map(a => {
    const el = document.createElement('div');
    el.className = 'worldlabel';
    el.innerHTML = a.html || a.text || '';
    if (labelLayer) labelLayer.appendChild(el);
    return { ...a, el };
  });

  /* render loop */
  let last = performance.now();
  let lastStats = 0;
  let frameNo = 0;
  let rafId = 0;
  let glWarned = false;
  function frame(now) {
    rafId = requestAnimationFrame(frame);
    if (document.hidden) { last = now; return; }
    const dt = Math.min(now - last, 90);
    last = now;
    frameNo++;
    // Reading pages paint every other frame: enough for a breathing backdrop.
    if (opts.calm && frameNo % 2 === 1) return;
    if (glr) {
      try {
        if (!glr.render(api, dt) && !glWarned) {
          glWarned = true;
          console.warn('moon3d WebGL2 frame was not drawn');
        }
      } catch (err) {
        if (!glWarned) { glWarned = true; console.warn('moon3d WebGL2 render failed', err); }
        return;
      }
    } else {
      let bytes;
      try { bytes = rawM.m3d_render(dt); } catch (err) { console.warn('render failed', err); return; }
      if (!bytes || bytes.length !== W * H * 4) return;
      image.data.set(bytes);
      offCtx.putImageData(image, 0, 0);
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.imageSmoothingEnabled = true;
      ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(off, 0, 0, canvas.width, canvas.height);
    }
    // anchors
    if (anchors.length) {
      const cw = window.innerWidth, ch = window.innerHeight;
      const active = document.body.dataset.zone;
      for (const a of anchors) {
        if (a.zone != null && active != null && String(a.zone) !== active) { a.el.classList.remove('show'); continue; }
        const p = api.m3d_project(a.x, a.y, a.z).split(',');
        const sx = parseFloat(p[0]) * cw, sy = parseFloat(p[1]) * ch;
        const vis = p[2] === '1' && sx > 40 && sx < cw - 40 && sy > 80 && sy < ch - 40;
        if (vis) { a.el.style.left = sx.toFixed(1) + 'px'; a.el.style.top = sy.toFixed(1) + 'px'; a.el.classList.add('show'); }
        else a.el.classList.remove('show');
      }
    }
    if (now - lastStats > 240) {
      lastStats = now;
      try {
        const s = JSON.parse(api.m3d_stats());
        document.querySelectorAll('[data-stat]').forEach(el => {
          const key = el.dataset.stat;
          if (key in s) el.textContent = typeof s[key] === 'number' ? String(s[key]) : String(s[key]);
        });
        if (opts.onStats) opts.onStats(s, api);
      } catch { /* ignore */ }
    }
  }
  rafId = requestAnimationFrame(frame);
  document.addEventListener('visibilitychange', () => { last = performance.now(); });
  return {
    M: api,
    render: () => { resize(); },
    stop: () => cancelAnimationFrame(rafId),
    gpu: !!glr,
  };
}

function announce(name) {
  const box = document.querySelector('.engine-pill');
  if (!box) return;
  let out = box.querySelector('.picked');
  if (!out) { out = document.createElement('span'); out.className = 'picked hide-sm'; box.appendChild(out); }
  out.innerHTML = ' · <b>' + name.replace(/[<>&]/g, '') + '</b>';
}

/* ---------- bootstrapping ---------- */
function ready(fn) {
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fn);
  else fn();
}

ready(() => {
  buildThemePanel();
  installInputRules();
  applyTheme();
  applyLang(lang);
  initRanges();
  initCopyButtons();
  if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    let pRaf = 0, mx = 0, my = 0;
    window.addEventListener('pointermove', (e) => {
      mx = (e.clientX / Math.max(window.innerWidth, 1)) * 2 - 1;
      my = (e.clientY / Math.max(window.innerHeight, 1)) * 2 - 1;
      if (!pRaf) {
        pRaf = requestAnimationFrame(() => {
          pRaf = 0;
          document.documentElement.style.setProperty('--mx', mx.toFixed(3));
          document.documentElement.style.setProperty('--my', my.toFixed(3));
        });
      }
    }, { passive: true });
  }
  const langBtn = document.getElementById('lang-btn');
  if (langBtn) langBtn.addEventListener('click', () => applyLang(lang === 'zh' ? 'en' : 'zh'));
  window.matchMedia('(prefers-color-scheme: dark)').addEventListener?.('change', () => { if (themePref === 'system') applyTheme(); });
  setInterval(() => { if (themePref === 'scheduled') applyTheme(); }, 60000);
});

window.Moon3DStudio = { boot, applyTheme, applyLang, initRanges, initCopyButtons, t };
