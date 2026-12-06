// Keyboard and mouse of the Roost desk cat. Port of CatRenderer.swift (KuroCat by chanke17, MIT).
import { keycaps, screenQuadPoint, canvasPoint } from './keymap.js';
import { MOUSE_BASE } from './physics.js';
import { css, blend, cal } from './color.js';

// KeyboardSkinSpec.builtIn(.classicMilk); built-in colours are "calibrated" RGB.
const KB = {
  mouseBody: cal(0.955, 0.950, 0.925), mouseBorder: cal(0.14, 0.14, 0.16), wheel: cal(0.96, 0.69, 0.16),
  base: cal(0.10, 0.10, 0.12), deck: cal(0.14, 0.14, 0.16), key: cal(0.968, 0.964, 0.942),
  keyBorder: cal(0.78, 0.77, 0.74, 0.75), accent: cal(0.97, 0.70, 0.16),
};
// EyeColorTheme.neonChartreuse.glowColor
export const GLOW = cal(0.77, 0.95, 0.24, 0.85);
const WHITE = { r: 1, g: 1, b: 1, a: 1 };

export function roundedQuad(ctx, tl, tr, br, bl, r) {
  ctx.moveTo((tl.x + tr.x) / 2, (tl.y + tr.y) / 2);
  ctx.arcTo(tr.x, tr.y, br.x, br.y, r);
  ctx.arcTo(br.x, br.y, bl.x, bl.y, r);
  ctx.arcTo(bl.x, bl.y, tl.x, tl.y, r);
  ctx.arcTo(tl.x, tl.y, tr.x, tr.y, r);
  ctx.closePath();
}

export function radialGlow(ctx, cx, cy, radius, c) {
  const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, radius);
  g.addColorStop(0, css(c));
  g.addColorStop(1, css({ ...c, a: 0 }));
  ctx.fillStyle = g;
  ctx.fillRect(cx - radius, cy - radius, radius * 2, radius * 2);
}

const keycapInset = (press) => {
  const travel = Math.max(0, Math.min(1, press)) * 0.032;
  return { side: 0.0042, top: 0.012 + travel, bottom: 0.046 - travel };
};
function keycapTopQuad(k, press) {
  const ki = keycapInset(press);
  const tv0 = k.sv0 + ki.top, tv1 = k.sv1 - ki.bottom;
  return [screenQuadPoint(k.su0 + ki.side, tv0), screenQuadPoint(k.su1 - ki.side, tv0),
    screenQuadPoint(k.su1 - ki.side, tv1), screenQuadPoint(k.su0 + ki.side, tv1)];
}

function drawKeycap(ctx, k, fill, press) {
  const lum = 0.2126 * fill.r + 0.7152 * fill.g + 0.0722 * fill.b;
  const dark = lum < 0.45;
  const top = dark ? blend(fill, { ...WHITE, a: fill.a }, 0.10) : fill;
  const skirt = blend(fill, { r: 0, g: 0, b: 0, a: fill.a }, dark ? 0.30 : 0.24);
  ctx.beginPath();
  roundedQuad(ctx, ...k.foot, 1.6);
  ctx.fillStyle = css({ ...skirt, a: fill.a });
  ctx.fill();
  ctx.strokeStyle = css(KB.keyBorder);
  ctx.lineWidth = 0.65;
  ctx.stroke();
  const q = keycapTopQuad(k, press);
  ctx.beginPath();
  roundedQuad(ctx, ...q, 1.2);
  ctx.fillStyle = css({ ...top, a: fill.a });
  ctx.fill();
  ctx.beginPath();
  ctx.moveTo(q[0].x + 0.4, q[0].y + 0.35);
  ctx.lineTo(q[1].x - 0.4, q[1].y + 0.35);
  ctx.strokeStyle = `rgba(255,255,255,${dark ? 0.16 : 0.55})`;
  ctx.lineWidth = 0.55;
  ctx.stroke();
}

const padU = 0.0028, padV = 0.014;
const KEYS = keycaps.map((cap) => {
  const su0 = 1 - (cap.xUnits + cap.widthUnits) + padU, su1 = 1 - cap.xUnits - padU;
  const sv0 = 1 - (cap.row + 1) / 5 + padV, sv1 = 1 - cap.row / 5 - padV;
  const q = (a, b) => screenQuadPoint(a, b);
  return { key: cap.key, su0, su1, sv0, sv1, fill: cap.isAmberAccent ? KB.accent : KB.key,
    foot: [q(su0, sv0), q(su1, sv0), q(su1, sv1), q(su0, sv1)],
    erase: [q(su0 - padU * 0.55, sv0 - padV * 0.45), q(su1 + padU * 0.55, sv0 - padV * 0.45),
      q(su1 + padU * 0.55, sv1 + padV * 0.45), q(su0 - padU * 0.55, sv1 + padV * 0.45)] };
});
const KEY_BY = Object.fromEntries(KEYS.map((k) => [k.key, k]));

function drawChassis(ctx) {
  const tl = screenQuadPoint(-0.012, -0.04), tr = screenQuadPoint(1.012, -0.04);
  const bl = screenQuadPoint(-0.016, 1.04), br = screenQuadPoint(1.016, 1.04);
  const d = 6;
  const dn = (p, dy) => ({ x: p.x, y: p.y + dy });
  ctx.beginPath(); roundedQuad(ctx, dn(tl, d + 2), dn(tr, d + 2), dn(br, d + 3), dn(bl, d + 3), 6);
  ctx.fillStyle = 'rgba(0,0,0,0.22)'; ctx.fill();
  ctx.beginPath(); roundedQuad(ctx, dn(tl, d), dn(tr, d), dn(br, d), dn(bl, d), 5.5);
  ctx.fillStyle = css(KB.base); ctx.fill();
  ctx.beginPath(); roundedQuad(ctx, tl, tr, br, bl, 5);
  ctx.fillStyle = css(KB.deck); ctx.fill();
}

// Resting keyboard, cached at the current pixel scale like the app's KeyboardBitmap.
let idleCache = null;
function idleKeyboard(scale) {
  if (idleCache && idleCache.scale === scale) return idleCache.canvas;
  const c = document.createElement('canvas');
  c.width = Math.ceil(360 * scale); c.height = Math.ceil(320 * scale);
  const g = c.getContext('2d');
  g.scale(scale, scale);
  drawChassis(g);
  for (const k of KEYS) drawKeycap(g, k, k.fill, 0);
  idleCache = { scale, canvas: c };
  return c;
}

export function drawKeyboard(ctx, physics, scale) {
  const idle = idleKeyboard(scale);
  ctx.drawImage(idle, 0, 0, 360, 320);
  for (const [key, glow] of physics.keyGlow) {
    if (glow <= 0.01) continue;
    const k = KEY_BY[key];
    if (!k) continue;
    ctx.save();
    ctx.beginPath(); roundedQuad(ctx, ...k.erase, 1.8); ctx.clip();
    ctx.beginPath(); drawChassis(ctx);
    ctx.restore();
    let rgba = k.fill;
    if (glow > 0.02) rgba = blend(rgba, GLOW, glow * 0.55);
    drawKeycap(ctx, k, rgba, glow);
  }
  for (const [key, glow] of physics.keyGlow) {
    if (glow <= 0.05) continue;
    const c = canvasPoint(key);
    radialGlow(ctx, c.x, c.y, 17 + glow * 6, { ...GLOW, a: 0.36 * glow });
  }
}

export function drawMouse(ctx, physics) {
  const mo = physics.mouseOffset.point;
  const pl = physics.mousePressLeft.value, pr = physics.mousePressRight.value, pm = physics.mousePressMiddle.value;
  const press = Math.max(pl, pr, pm) * 1.6;
  ctx.save();
  ctx.translate(MOUSE_BASE.x + mo.x, MOUSE_BASE.y + mo.y + press);
  ctx.rotate(0.22);
  ctx.fillStyle = 'rgba(0,0,0,0.24)';
  ctx.beginPath(); ctx.ellipse(0, 6, 13.5, 15.5, 0, 0, Math.PI * 2); ctx.fill();
  const body = () => { ctx.beginPath(); ctx.ellipse(0, 0, 13.5, 16.5, 0, 0, Math.PI * 2); };
  body(); ctx.fillStyle = css(KB.mouseBody); ctx.fill();
  const flash = (x, p) => {
    if (p <= 0.05) return;
    ctx.save(); body(); ctx.clip();
    ctx.fillStyle = css(cal(0.79, 0.95, 0.25, 0.38 * p)); ctx.fillRect(x, 0, 14, 17);
    ctx.restore();
  };
  flash(0, pl); flash(-14, pr);
  ctx.beginPath(); ctx.moveTo(0, 16); ctx.lineTo(0, 1.5);
  ctx.strokeStyle = css({ ...KB.mouseBorder, a: 0.32 }); ctx.lineWidth = 1.05; ctx.stroke();
  const wp = Math.max(0, Math.min(1, pm));
  ctx.beginPath(); ctx.roundRect(-1.9, 2.5 + wp, 3.8, 8.5 - wp, 1.9);
  ctx.fillStyle = css(blend(KB.wheel, WHITE, 0.6 * wp)); ctx.fill();
  body(); ctx.strokeStyle = css(KB.mouseBorder); ctx.lineWidth = 1.7; ctx.stroke();
  ctx.restore();
}
