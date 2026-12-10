// Live desk cat for the website: canvas, frame loop and page input around CatScene.
// Engine ported from KuroCat by chanke17 (MIT, see LICENSE.txt next to this file).
import { CatScene } from './scene.js';
import { fromCode, keycaps, canvasPoint } from './keymap.js';
import { MOUSE_BASE } from './physics.js';
import COATS from './coats.js';

// Visible part of the 360x320 canvas, matching the still frames: x 2..350, top at y 34.
const VIEW = { x: 2, y: 34, w: 348 };
const IDLE_FPS = 30;
const now = () => performance.now() / 1000;

export function mountCat({ board, canvas, coat = 'ginger-tabby', onKey = () => {} }) {
  const ctx = canvas.getContext('2d');
  const scene = new CatScene(now());
  let isOn = false, visible = false, raf = 0, lastDraw = 0, k = 1, dpr = 1, rect = null;
  let pointer = { x: 0, y: 0 }, pressedKey = null, mouseDown = false;

  const setCoat = (slug) => { coat = slug; const c = COATS[slug]; scene.showSkin(c ? c.json : null, c ? c.id : 'Classic-Black'); wake(); };
  setCoat(coat);

  function measure() {
    rect = board.getBoundingClientRect();
    dpr = Math.min(3, window.devicePixelRatio || 1);
    k = rect.width / VIEW.w;
    const w = Math.round(rect.width * dpr), h = Math.round(rect.height * dpr);
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
  }
  // Board pixel (client coords) -> canvas units.
  const toCanvas = (cx, cy) => ({ x: (cx - rect.left) / k + VIEW.x, y: (cy - rect.top) / k + VIEW.y });

  function frameRect() {
    // Screen rect of the full logical canvas with y up, as the engine expects.
    const left = rect.left - VIEW.x * k, top = rect.top - VIEW.y * k;
    return { x: left, y: -(top + 320 * k), width: 360 * k, height: 320 * k };
  }

  function render() {
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    const s = k * dpr;
    ctx.setTransform(s, 0, 0, s, -VIEW.x * s, -VIEW.y * s);
    scene.draw(ctx, s);
  }

  function tick(ms) {
    raf = 0;
    if (!visible) return;
    const t = ms / 1000;
    const busy = scene.hasMotion || scene.hasHeldInput;
    if (busy || t - lastDraw >= 1 / IDLE_FPS - 0.004) {
      measure();
      if (rect.width < 20) { raf = requestAnimationFrame(tick); return; } // not laid out yet
      scene.step({ x: pointer.x, y: -pointer.y }, frameRect(), now());
      render();
      lastDraw = t;
      if (!board.classList.contains('live')) board.classList.add('live');
    }
    // Asleep and settled: freeze the frame until something wakes it.
    if (scene.canFreeze) return;
    raf = requestAnimationFrame(tick);
  }

  function wake() {
    if (!visible || raf) return;
    scene.resumeFrames(now());
    raf = requestAnimationFrame(tick);
  }

  function setVisible(v) {
    visible = v && !document.hidden;
    if (visible) wake();
    else { if (raf) cancelAnimationFrame(raf); raf = 0; scene.resetInput(); }
  }

  // Keyboard: the paw presses the key you press.
  const typing = (e) => { const t = e.target; return t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName)); };
  addEventListener('keydown', (e) => {
    if (!visible || typing(e) || e.repeat) return;
    const key = fromCode(e.code);
    if (!key) return;
    if (key === 'space' && e.target === document.body) e.preventDefault(); // keep the page still while typing at the cat
    scene.key(key, true, now());
    onKey();
    wake();
  });
  addEventListener('keyup', (e) => { const key = fromCode(e.code); if (key) { scene.key(key, false, now()); wake(); } });
  addEventListener('blur', () => scene.resetInput());

  // The eyes follow the pointer anywhere on the page.
  addEventListener('pointermove', (e) => {
    pointer = { x: e.clientX, y: e.clientY };
    if (visible) wake();
  }, { passive: true });

  // Petting the head, clicking the tiny mouse, tapping keycaps.
  const nearestKey = (p) => {
    let best = null, bd = 13;
    for (const c of keycaps) { const q = canvasPoint(c.key), d = Math.hypot(q.x - p.x, q.y - p.y); if (d < bd) { bd = d; best = c.key; } }
    return best;
  };
  const onMouse = (p) => {
    const mo = scene.physics.mouseOffset.point;
    return Math.hypot(p.x - (MOUSE_BASE.x + mo.x), p.y - (MOUSE_BASE.y + mo.y)) < 19;
  };
  canvas.addEventListener('pointerdown', (e) => {
    measure();
    const p = toCanvas(e.clientX, e.clientY), t = now();
    pointer = { x: e.clientX, y: e.clientY };
    if (onMouse(p)) { mouseDown = true; scene.mouse(e.button === 2 ? 1 : 0, true, t); }
    else if ((pressedKey = nearestKey(p))) { scene.key(pressedKey, true, t); onKey(); }
    else if (scene.hit(p) === 'head') {
      // A tap alone counts as a small stroke, so touch screens can pet too.
      scene.physics.registerPetStroke(p, 14, true, t);
    }
    wake();
  });
  canvas.addEventListener('pointermove', (e) => {
    if (!rect) return;
    const p = toCanvas(e.clientX, e.clientY);
    canvas.style.cursor = scene.hit(p) === 'head' || onMouse(p) || nearestKey(p) ? 'pointer' : '';
    const v = scene.input.mouseVelocity;
    const speed = e.pointerType === 'mouse' ? Math.hypot(v.dx, v.dy) : 0;
    scene.pointerMoved(p, speed, now());
    wake();
  });
  const release = () => {
    const t = now();
    if (mouseDown) { mouseDown = false; scene.mouse(0, false, t); scene.mouse(1, false, t); }
    if (pressedKey) { scene.key(pressedKey, false, t); pressedKey = null; }
    wake();
  };
  canvas.addEventListener('pointerup', release);
  canvas.addEventListener('pointercancel', release);
  canvas.addEventListener('pointerleave', () => scene.pointerMoved(null, 0, now()));
  canvas.addEventListener('contextmenu', (e) => e.preventDefault());

  addEventListener('resize', () => { measure(); if (visible && rect.width >= 20) { render(); wake(); } }, { passive: true });
  document.addEventListener('visibilitychange', () => setVisible(isOn));
  measure();

  // "Watch an AI agent": the Claude Code moods from the app in one short run.
  let demo = [];
  function agentDemo() {
    demo.forEach(clearTimeout);
    const at = (ms, mood, party) => demo.push(setTimeout(() => { scene.setAgentMood(mood, party, now()); wake(); }, ms));
    at(0, 'thinking');      // glasses on while it works
    at(3600, 'needsYou');   // waves with a "!" while it waits on you
    at(7600, 'idle', true); // turn done: paws up, confetti
  }

  return {
    setCoat,
    agentDemo,
    setVisible: (v) => { isOn = v; setVisible(v); },
  };
}
