// Cat body, tail and ears. Port of CatRenderer.swift (KuroCat by chanke17, MIT).
import { css, calibrated, cal } from './color.js';
import { jawSide } from './skin.js';

export const RIG = { yawPerUnit: 0.5, pitchPerUnit: 0.36, headShiftPerYaw: 7.5, domeRadiusX: 46, domeRadiusY: 40,
  domeDepth: 29.6, planeDepth: 27.5, lieSquash: 0.42, squashWiden: 0.55, lieWiden: 0.03 };
export const STD = {
  headLift: 0, cheekHalfW: 42.5, crownCtrlW: 26.0, crownBaseY: -30.0, cheekY: 5.0, cheekCtrlTopY: -14.0, neckPinchX: 2.5, neckCtrlY: 24.0,
  hipHalfW: 49.0, waistCtrlW: 51.5, waistCtrlY: -48.0, botOuterW: 47.0, botInnerW: 36.0, botHalfW: 24.0,
  earFold: 0.06, earLen: 32.0, earInX: 9.0, earInY: -16.0, earOutX: 35.0, earOutY: -5.0, earTipX: 24.5, earTipY: -20.0, earTipSpread: 3.8,
  tailWidth: 11.0, hindLeftX: -35.0, hindW: 17.0, hindRightX: 18.0, hindLeftY: 3.0, hindLeftH: 11.0, hindStaggerY: 4.5, hindStaggerH: 12.5,
  idleTopDY: 30, idleTopX: 18.0, idleBotX: 16.0, shoulderX: 20.0, limbStartW: 19.0, limbEndW: 13.5, sleekEyes: false,
};
export const build = () => STD; // no bundled coat uses the sleek build
export const OUTLINE_W = 1.8;
export const OUTLINE = cal(1, 1, 1, 0.96);
export const around = (v, c, k) => (k === 1 ? v : c + (v - c) * k);
export const smoothstep = (e0, e1, x) => { const t = Math.max(0, Math.min(1, (x - e0) / Math.max(0.0001, e1 - e0))); return t * t * (3 - 2 * t); };
export const smooth = (v) => { const u = Math.max(0, Math.min(1, v)); return u * u * (3 - 2 * u); };
export const SHARED_SLEEP_IDS = ['builtin:0', 'builtin:1', 'builtin:2', 'builtin:3'];

/** Skin colour as CSS: built-ins are calibrated RGB, everything else sRGB (CatRenderer.sc). */
export function sc(c, skin, alpha = 1) {
  const a = { r: c.r, g: c.g, b: c.b, a: c.a * alpha };
  return css(skin.builtIn ? calibrated(a) : a);
}

export function project3D(x, y, z, yawRad, pitchRad) {
  const cy = Math.cos(yawRad), sy = Math.sin(yawRad);
  const x1 = x * cy + z * sy, z1 = -x * sy + z * cy;
  const cp = Math.cos(pitchRad), sp = Math.sin(pitchRad);
  return { x: x1, y: y * cp + z1 * sp, z: -y * sp + z1 * cp };
}

export function headTransform(yaw, pitch, tilt, headScale, isDome) {
  const yr = yaw * RIG.yawPerUnit, pr = pitch * RIG.pitchPerUnit;
  const cy = Math.cos(yr), sy = Math.sin(yr), cp = Math.cos(pr), sp = Math.sin(pr), cT = Math.cos(tilt), sT = Math.sin(tilt);
  return (p, skull, white = false) => {
    let px, py;
    if (skull) { px = p.x; py = p.y; } else {
      let depth;
      if (isDome) {
        const rx = p.x / RIG.domeRadiusX, ry = p.y / RIG.domeRadiusY;
        const r = Math.max(0, 1 - rx * rx - ry * ry);
        depth = RIG.domeDepth * (white ? r * r * (3 - 2 * r) : Math.sqrt(r));
      } else depth = RIG.planeDepth;
      px = p.x * cy + depth * sy;
      const z1 = -p.x * sy + depth * cy;
      py = p.y * cp + z1 * sp;
    }
    px *= headScale; py *= headScale;
    return { x: px * cT - py * sT, y: px * sT + py * cT };
  };
}

export function bodyTransform(bodyWidth, bodySquash, lieIntensity, bodyTilt) {
  const lieS = smooth(lieIntensity);
  const sy = bodySquash * (1 - lieS * RIG.lieSquash);
  const sx = (1 + (1 - bodySquash) * RIG.squashWiden) * (1 + lieS * RIG.lieWiden) * bodyWidth;
  const c = Math.cos(bodyTilt), s = Math.sin(bodyTilt);
  return (p) => { const rx = p.x * sx, ry = p.y * sy; return { x: rx * c - ry * s, y: rx * s + ry * c }; };
}

export function polyline(ctx, pts, closed, map) {
  pts.forEach((pt, i) => { const p = map ? map(pt) : pt; if (i === 0) ctx.moveTo(p.x, p.y); else ctx.lineTo(p.x, p.y); });
  if (closed) ctx.closePath();
}

const isMilk = (m) => Math.abs(m.color.r - 242 / 255) < 0.01 && Math.abs(m.color.g - 238 / 255) < 0.01 && Math.abs(m.color.b - 228 / 255) < 0.01;
const skipJawHeadClip = (m) => m.clipToBib || (m.space === 'head' && !m.stroke && isMilk(m) && m.points.some((p) => Math.abs(p.x) > 46));

export function drawMark(ctx, mark, skin, map, cap = 'round') {
  if (!mark.points.length) return;
  const mapped = mark.points.map(map);
  const color = sc(mark.color, skin);
  ctx.save();
  if (!mark.stroke) {
    ctx.beginPath(); polyline(ctx, mapped, true); ctx.fillStyle = color; ctx.fill();
    ctx.restore(); return;
  }
  const w = mark.width > 0 ? mark.width : 2;
  const single = mapped.length <= 1 || mapped.slice(1).every((p) => Math.hypot(p.x - mapped[0].x, p.y - mapped[0].y) < 0.001);
  if (single) {
    if (cap === 'round') { ctx.beginPath(); ctx.arc(mapped[0].x, mapped[0].y, w / 2, 0, Math.PI * 2); ctx.fillStyle = color; ctx.fill(); }
    ctx.restore(); return;
  }
  ctx.beginPath(); polyline(ctx, mapped, false);
  ctx.strokeStyle = color; ctx.lineWidth = w; ctx.lineCap = cap; ctx.lineJoin = 'round'; ctx.stroke();
  ctx.restore();
}
export function drawRegion(ctx, region, skin, map) {
  ctx.beginPath(); polyline(ctx, region.flat, true, map); ctx.fillStyle = sc(region.fill, skin); ctx.fill();
}

/** drawClampedPartGradient: linear gradient from..stop..to, padded beyond both ends, over the current clip. */
export function fillPartGradient(ctx, g, start, end, skin) {
  if (Math.hypot(end.x - start.x, end.y - start.y) < 1) { ctx.fillStyle = sc(g.to, skin); ctx.fillRect(-2000, -2000, 4000, 4000); return; }
  const gr = ctx.createLinearGradient(start.x, start.y, end.x, end.y);
  const stop = Math.max(0.1, Math.min(0.9, g.stop));
  gr.addColorStop(0, sc(g.from, skin)); gr.addColorStop(stop, sc(g.to, skin)); gr.addColorStop(1, sc(g.to, skin));
  ctx.fillStyle = gr; ctx.fillRect(-2000, -2000, 4000, 4000);
}

// Offscreen layer at the same device transform, composited back as one image
// (stands in for CG transparency layers and clips to stroked paths).
const pool = [];
export function layer(ctx, draw, alpha = 1) {
  const t = ctx.getTransform();
  const w = ctx.canvas.width, h = ctx.canvas.height;
  let c = pool.pop();
  if (!c) c = document.createElement('canvas');
  if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
  const g = c.getContext('2d');
  g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, w, h);
  g.setTransform(t);
  draw(g);
  g.globalCompositeOperation = 'source-over';
  ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha *= alpha; ctx.drawImage(c, 0, 0); ctx.restore();
  pool.push(c);
}
export function strokeClipped(ctx, drawContent, buildPath, width, cap = 'round') {
  layer(ctx, (g) => {
    drawContent(g);
    g.globalCompositeOperation = 'destination-in';
    g.beginPath(); buildPath(g);
    g.lineWidth = width; g.lineCap = cap; g.lineJoin = 'round'; g.strokeStyle = '#000'; g.stroke();
  });
}

// ---------------- Tail ----------------
export function tailCurve(seatX, seatY, ph, skin) {
  const p = ph.tailPhase;
  const hunt = Math.max(0, Math.min(1, ph.huntIntensity.value));
  const agility = Math.max(0, Math.min(1, ph.tailAgility.value));
  const lieS = smooth(ph.lieIntensity.value);
  const wag1 = Math.sin(p) * (8 + hunt * 5.5 + agility * 4), wag2 = Math.cos(p * 1.3) * (6 + hunt * 4.5 + agility * 3.5);
  const huntDrop = hunt * 14;
  const bw = skin.shape.bodyWidth, tl = skin.shape.tailLength;
  const shift = bw === 1 ? 0 : 34 * bw - 34;
  const tdy = skin.shape.tailRootY;
  const baseRoot = { x: seatX + 34 + shift, y: seatY - 6 + tdy };
  const reach = Math.max(0, Math.min(1, ph.tailTyping.value));
  const target = ph.tailTip.point;
  const fs = (1 - reach) * (1 - lieS);
  const fx = ph.tailFlick.point.x * fs, fy = ph.tailFlick.point.y * fs, curl = ph.tailCurl.value * fs;
  let c1 = { x: seatX + 64 + shift + 12 * reach + fx * 0.25, y: seatY + 2 + tdy + wag1 * 0.35 + huntDrop * 0.4 - 18 * reach + fy * 0.22 + curl * 0.35 };
  let ic2 = { x: seatX + 66 + wag2 * 0.4 + shift + fx * 0.65 - curl * 0.45, y: seatY - 26 + tdy + wag1 * 0.7 + huntDrop + fy * 0.6 - curl * 0.55 };
  let itip = { x: seatX + 91 + wag2 * 0.5 + shift + fx, y: seatY - 30 + tdy + wag1 * 0.85 + huntDrop + fy };
  if (tl !== 1) {
    const a = (q) => ({ x: around(q.x, baseRoot.x, tl), y: around(q.y, baseRoot.y, tl) });
    c1 = a(c1); ic2 = a(ic2); itip = a(itip);
  }
  const c2 = { x: ic2.x + (target.x + 24 - ic2.x) * reach, y: ic2.y + (target.y - 30 - ic2.y) * reach };
  const tip = { x: itip.x + (target.x - itip.x) * reach, y: itip.y + (target.y - itip.y) * reach };
  const sw = Math.sin(p * 0.6) * 2;
  const L = (a, b) => ({ x: a.x + (b.x - a.x) * lieS, y: a.y + (b.y - a.y) * lieS });
  const curve = {
    root: L(baseRoot, { x: seatX + 40 + shift, y: seatY - 2 }), c1: L(c1, { x: seatX + 54 + shift, y: seatY + 13 }),
    c2: L(c2, { x: seatX + 14, y: seatY + 17 }), tip: L(tip, { x: seatX - 28, y: seatY + 8 + sw }), thickness: skin.shape.tailThickness,
  };
  curve.at = (q) => {
    const t = Math.max(0, Math.min(1, q.x / 100)), u = 1 - t;
    const { root, c1: a, c2: b, tip: d } = curve;
    const x = u * u * u * root.x + 3 * u * u * t * a.x + 3 * u * t * t * b.x + t * t * t * d.x;
    const y = u * u * u * root.y + 3 * u * u * t * a.y + 3 * u * t * t * b.y + t * t * t * d.y;
    const dx = 3 * u * u * (a.x - root.x) + 6 * u * t * (b.x - a.x) + 3 * t * t * (d.x - b.x);
    const dy = 3 * u * u * (a.y - root.y) + 6 * u * t * (b.y - a.y) + 3 * t * t * (d.y - b.y);
    const len = Math.max(0.001, Math.hypot(dx, dy)), n = q.y * curve.thickness;
    return { x: x - dy / len * n, y: y + dx / len * n };
  };
  return curve;
}

const lerpPt = (a, b, t) => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
export function splitCubic(p0, p1, p2, p3, rawT) {
  const t = Math.max(0, Math.min(1, rawT));
  const q0 = lerpPt(p0, p1, t), q1 = lerpPt(p1, p2, t), q2 = lerpPt(p2, p3, t);
  const r0 = lerpPt(q0, q1, t), r1 = lerpPt(q1, q2, t), s = lerpPt(r0, r1, t);
  return [[p0, q0, r0, s], [s, r1, q2, p3]];
}
export function tailFrontSplitT(c, seatX, bodyWidth, lieIntensity) {
  const lieS = smooth(lieIntensity);
  const hipRight = seatX + 49 * bodyWidth * (1 + lieS * RIG.lieWiden);
  let prev = c.root.x - hipRight;
  for (let i = 1; i <= 24; i++) {
    const t = i / 24, u = 1 - t;
    const x = u * u * u * c.root.x + 3 * u * u * t * c.c1.x + 3 * u * t * t * c.c2.x + t * t * t * c.tip.x;
    const dx = x - hipRight;
    if (dx < 0 && prev >= 0) return Math.max(0, t - 0.04);
    if (dx > 12 && i >= 4) return t;
    prev = dx;
  }
  return 0.28;
}

export function drawTail(ctx, seatX, seatY, ph, skin, outlineOnly = false, tStart = 0, tEnd = 1) {
  const curve = tailCurve(seatX, seatY, ph, skin);
  const awake = STD.tailWidth * skin.shape.tailThickness;
  const lieS = smooth(ph.lieIntensity.value);
  const shared = SHARED_SLEEP_IDS.includes(skin.id) ? lieS : 0;
  const width = awake + (STD.tailWidth - awake) * shared;
  ctx.save();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  if (outlineOnly) {
    ctx.beginPath(); ctx.moveTo(curve.root.x, curve.root.y);
    ctx.bezierCurveTo(curve.c1.x, curve.c1.y, curve.c2.x, curve.c2.y, curve.tip.x, curve.tip.y);
    ctx.strokeStyle = css(OUTLINE); ctx.lineWidth = width + OUTLINE_W * 2; ctx.stroke();
    ctx.restore(); return;
  }
  let seg = [curve.root, curve.c1, curve.c2, curve.tip];
  if (tStart > 0.001 || tEnd < 0.999) {
    seg = splitCubic(...seg, tStart)[1];
    if (tEnd < 0.999) seg = splitCubic(...seg, Math.max(0, Math.min(1, (tEnd - tStart) / Math.max(1e-4, 1 - tStart))))[0];
  }
  const segPath = (g) => { g.moveTo(seg[0].x, seg[0].y); g.bezierCurveTo(seg[1].x, seg[1].y, seg[2].x, seg[2].y, seg[3].x, seg[3].y); };
  const grad = skin.partGradients.tail;
  if (grad) {
    strokeClipped(ctx, (g) => fillPartGradient(g, grad, curve.root, curve.tip, skin), segPath, width);
  } else {
    ctx.beginPath(); segPath(ctx); ctx.strokeStyle = sc(skin.palette.tail, skin); ctx.lineWidth = width; ctx.stroke();
  }
  if (lieS > 0.35 && tEnd > 0.65) {
    const a = Math.min(1, (lieS - 0.35) / 0.45) * 0.72;
    ctx.beginPath(); ctx.moveTo(curve.root.x - 4, curve.root.y - 3);
    ctx.bezierCurveTo(curve.c1.x - 6, curve.c1.y - 5.5, curve.c2.x, curve.c2.y - 5.5, curve.tip.x + 2, curve.tip.y - 4.5);
    ctx.strokeStyle = sc(skin.palette.crease, skin, a); ctx.lineWidth = 1.45; ctx.stroke();
  }
  const hasArt = skin.regions.some((r) => r.space === 'tail') || skin.marks.some((m) => m.space === 'tail');
  if (hasArt || skin.palette.tailTip) {
    strokeClipped(ctx, (g) => {
      for (const r of skin.regions) if (r.space === 'tail') drawRegion(g, r, skin, curve.at);
      if (skin.palette.tailTip && tEnd > 0.78) {
        const s = splitCubic(curve.root, curve.c1, curve.c2, curve.tip, 0.78)[1];
        g.beginPath(); g.moveTo(s[0].x, s[0].y); g.bezierCurveTo(s[1].x, s[1].y, s[2].x, s[2].y, s[3].x, s[3].y);
        g.strokeStyle = sc(skin.palette.tailTip, skin); g.lineWidth = width + 2; g.lineCap = 'round'; g.stroke();
      }
      for (const m of skin.marks) if (m.space === 'tail') drawMark(g, m, skin, curve.at, 'butt');
    }, segPath, width);
  }
  ctx.restore();
}

// ---------------- Ears ----------------
function drawEar3D(ctx, isLeft, yawRad, pitchRad, fold, twitch, skin, outlineOnly) {
  const bd = STD, S = skin.shape;
  const sign = isLeft ? -1 : 1;
  const fa = sign * (bd.earFold + fold * 0.34) + twitch;
  const tipDx = Math.sin(fa) * bd.earLen, tipDy = -Math.cos(fa) * bd.earLen;
  const shiftX = (bd.earInX + bd.earOutX) * 0.5 * (S.earSpacing - 1);
  let inB = project3D(sign * (bd.earInX + shiftX), bd.earInY, 0, yawRad, pitchRad);
  let outB = project3D(sign * (bd.earOutX + shiftX), bd.earOutY, -2, yawRad, pitchRad);
  let tip = project3D(sign * (bd.earTipX + shiftX) + tipDx, bd.earTipY + tipDy, -3, yawRad, pitchRad);
  const scaleAround = (k, withTip) => {
    const m = { x: (inB.x + outB.x) / 2, y: (inB.y + outB.y) / 2 };
    const f = (q) => ({ x: around(q.x, m.x, k), y: around(q.y, m.y, k) });
    inB = f(inB); outB = f(outB); if (withTip) tip = f(tip);
  };
  if (S.earSize !== 1) scaleAround(S.earSize, true);
  if (S.earBaseWidth !== 1) scaleAround(S.earBaseWidth, false);
  const ep = S.earPointiness;
  const spread = bd.earTipSpread / ep;
  const tL = { x: tip.x - sign * spread, y: tip.y + 2.8 }, tR = { x: tip.x + sign * spread, y: tip.y + 3.2 };
  const ear = (g) => {
    g.moveTo(inB.x, inB.y);
    g.quadraticCurveTo((inB.x + tL.x) / 2 - sign * 1.5, (inB.y + tL.y) / 2 - 2, tL.x, tL.y);
    g.quadraticCurveTo(tip.x, tip.y - 2.2 * ep, tR.x, tR.y);
    g.quadraticCurveTo((outB.x + tR.x) / 2 + sign * 2.5, (outB.y + tR.y) / 2 - 2, outB.x, outB.y);
    g.closePath();
  };
  ctx.save();
  if (outlineOnly) {
    ctx.beginPath(); ear(ctx);
    ctx.strokeStyle = css(OUTLINE); ctx.lineWidth = OUTLINE_W * 2; ctx.lineJoin = 'round'; ctx.lineCap = 'round'; ctx.stroke();
    ctx.restore(); return;
  }
  const space = isLeft ? 'leftEar' : 'rightEar';
  const eg = skin.partGradients[space];
  if (eg) {
    ctx.save(); ctx.beginPath(); ear(ctx); ctx.clip();
    fillPartGradient(ctx, eg, { x: (inB.x + outB.x) / 2, y: (inB.y + outB.y) / 2 }, tip, skin);
    ctx.restore();
  } else {
    ctx.beginPath(); ear(ctx); ctx.fillStyle = sc(skin.palette.earOuter, skin); ctx.fill();
  }
  if (skin.palette.earInner) {
    const inI = { x: inB.x + (tip.x - inB.x) * 0.24 + sign * 3, y: inB.y + (tip.y - inB.y) * 0.16 };
    const outI = { x: outB.x + (tip.x - outB.x) * 0.2 - sign * 3.8, y: outB.y + (tip.y - outB.y) * 0.18 };
    const tipI = { x: (inB.x + outB.x) * 0.16 + tip.x * 0.68, y: (inB.y + outB.y) * 0.14 + tip.y * 0.72 + 2.5 };
    ctx.beginPath(); ctx.moveTo(inI.x, inI.y);
    ctx.quadraticCurveTo((inI.x + tipI.x) / 2 - sign * 0.8, (inI.y + tipI.y) / 2, tipI.x, tipI.y);
    ctx.quadraticCurveTo((outI.x + tipI.x) / 2 + sign * 1.2, (outI.y + tipI.y) / 2, outI.x, outI.y);
    ctx.closePath(); ctx.fillStyle = sc(skin.palette.earInner, skin); ctx.fill();
  }
  if (skin.regions.some((r) => r.space === space) || skin.marks.some((m) => m.space === space)) {
    const m = { x: (inB.x + outB.x) / 2, y: (inB.y + outB.y) / 2 };
    const map = (p) => { const u = p.x / 100, v = -p.y / 100; return { x: m.x + u * (outB.x - inB.x) + v * (tip.x - m.x), y: m.y + u * (outB.y - inB.y) + v * (tip.y - m.y) }; };
    ctx.save(); ctx.beginPath(); ear(ctx); ctx.clip();
    for (const r of skin.regions) if (r.space === space) drawRegion(ctx, r, skin, map);
    for (const mk of skin.marks) if (mk.space === space) drawMark(ctx, mk, skin, map);
    ctx.restore();
  }
  ctx.restore();
}

export function drawEars(ctx, center, ph, skin, outlineOnly = false) {
  ctx.save();
  ctx.translate(center.x, center.y);
  ctx.rotate(ph.headTilt.value);
  if (skin.shape.headScale !== 1) ctx.scale(skin.shape.headScale, skin.shape.headScale);
  const yr = ph.headYaw.value * RIG.yawPerUnit, pr = ph.headPitch.value * RIG.pitchPerUnit;
  const tw = ph.earTwitch.value * 0.045;
  drawEar3D(ctx, true, yr, pr, ph.earFold.value, tw, skin, outlineOnly);
  drawEar3D(ctx, false, yr, pr, ph.earFold.value, -tw, skin, outlineOnly);
  ctx.restore();
}

// ---------------- Unified silhouette ----------------
export function drawSilhouette(ctx, seatX, seatY, head, breath, ph, skin, outlineOnly = false) {
  const bd = STD, pal = skin.palette;
  const yaw = ph.headYaw.value, pitch = ph.headPitch.value, hTilt = ph.headTilt.value, bTilt = ph.bodyTilt.value;
  const hs = skin.shape.headScale, bw = skin.shape.bodyWidth;
  const cH = Math.cos(hTilt), sH = Math.sin(hTilt);
  const H = (lx, ly) => { const x = lx * hs, y = ly * hs; return { x: head.x + x * cH - y * sH, y: head.y + x * sH + y * cH }; };
  const cB = Math.cos(bTilt), sB = Math.sin(bTilt);
  const lie = Math.max(0, Math.min(1, ph.lieIntensity.value)), lieS = smooth(lie);
  const sy = ph.bodySquash.value * (1 - lieS * RIG.lieSquash);
  const sx = (1 + (1 - ph.bodySquash.value) * RIG.squashWiden) * (1 + lieS * RIG.lieWiden);
  const B = (lx, ly) => { const rx = lx * bw * sx, ry = ly * sy; return { x: seatX + rx * cB - ry * sB, y: seatY + rx * sB + ry * cB }; };
  const shared = SHARED_SLEEP_IDS.includes(skin.id) ? lieS : 0;
  const ss = (a, c) => a + (c - a) * shared;
  const cheekShift = yaw * 3, crownDrop = pitch * 2;
  const cheekHalfW = ss(bd.cheekHalfW * skin.shape.cheekFullness, STD.cheekHalfW);
  const crownCtrlW = bd.crownCtrlW, crownBaseY = bd.crownBaseY, cheekY = bd.cheekY, neckPinchX = bd.neckPinchX, neckCtrlY = bd.neckCtrlY;
  const { hipHalfW, waistCtrlW, waistCtrlY, botOuterW, botInnerW, botHalfW, cheekCtrlTopY } = bd;
  const lX = -cheekHalfW + cheekShift * 0.4, rX = cheekHalfW + cheekShift * 0.4;
  const crown = H(cheekShift * 0.2, crownBaseY + crownDrop), rCheek = H(rX, cheekY), rHip = B(hipHalfW, -14), rBot = B(botHalfW, 12);
  const lBot = B(-botHalfW, 12), lHip = B(-hipHalfW, -14), lCheek = H(lX, cheekY);
  const nw = skin.shape.neckWidth, nc = cheekShift * 0.4;
  const rNeckX = nc + (rX - neckPinchX - nc) * nw, lNeckX = nc + (lX + neckPinchX - nc) * nw;
  const nww = waistCtrlW * (1 + (nw - 1) * 0.32);
  const cv = (g, c1, c2, p) => g.bezierCurveTo(c1.x, c1.y, c2.x, c2.y, p.x, p.y);
  const path = (g) => {
    g.moveTo(crown.x, crown.y);
    cv(g, H(crownCtrlW + cheekShift * 0.3, crownBaseY + crownDrop), H(rX + 1.5, cheekCtrlTopY), rCheek);
    cv(g, H(rNeckX, neckCtrlY), B(nww, waistCtrlY + breath * 0.5), rHip);
    cv(g, B(botOuterW, 5), B(botInnerW, 12), rBot);
    g.lineTo(lBot.x, lBot.y);
    cv(g, B(-botInnerW, 12), B(-botOuterW, 5), lHip);
    cv(g, B(-nww, waistCtrlY + breath * 0.5), H(lNeckX, neckCtrlY), lCheek);
    cv(g, H(lX - 1.5, cheekCtrlTopY), H(-crownCtrlW + cheekShift * 0.3, crownBaseY + crownDrop), crown);
    g.closePath();
  };
  const stagger = skin.shape.pawStagger;
  const hindW = bd.hindW;
  const lhx = bw === 1 ? bd.hindLeftX : (bd.hindLeftX + bd.hindW * 0.5) * bw - bd.hindW * 0.5;
  const rhx = bw === 1 ? bd.hindRightX : (bd.hindRightX + bd.hindW * 0.5) * bw - bd.hindW * 0.5;
  const leftHindX = ss(lhx, STD.hindLeftX), rightHindX = ss(rhx, STD.hindRightX);
  const leftHindY = bd.hindLeftY, leftHindH = bd.hindLeftH;
  const rightHindY = ss(bd.hindLeftY + (bd.hindStaggerY - bd.hindLeftY) * stagger, STD.hindStaggerY);
  const rightHindH = ss(bd.hindLeftH + (bd.hindStaggerH - bd.hindLeftH) * stagger, STD.hindStaggerH);
  const rightTucked = ph.hindFootActive.value < 0.35;
  const ell = (g, x, y, w, h) => { g.moveTo(x + w, y + h / 2); g.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2); };

  if (outlineOnly) {
    ctx.save();
    ctx.strokeStyle = css(OUTLINE); ctx.lineWidth = OUTLINE_W * 2; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
    ctx.beginPath(); path(ctx); ctx.stroke();
    ctx.translate(seatX, seatY); ctx.rotate(bTilt); ctx.scale(sx, sy);
    ctx.beginPath(); ell(ctx, leftHindX, leftHindY, hindW, leftHindH);
    if (rightTucked) ell(ctx, rightHindX, rightHindY, hindW, rightHindH);
    ctx.stroke();
    ctx.restore();
    return;
  }

  const parts = ['head', 'skull', 'body'];
  const hasRegions = skin.regions.some((r) => parts.includes(r.space));
  const hasMarks = skin.marks.some((m) => parts.includes(m.space));
  const hasHeadBody = pal.headBody && (pal.headBody.r !== pal.body.r || pal.headBody.g !== pal.body.g || pal.headBody.b !== pal.body.b);
  ctx.save();
  if (!pal.bodyShade) { ctx.beginPath(); path(ctx); ctx.fillStyle = sc(pal.body, skin); ctx.fill(); }
  if (pal.bodyShade || hasHeadBody || skin.partGradients.body || skin.partGradients.head || hasRegions || hasMarks) {
    ctx.save(); ctx.beginPath(); path(ctx); ctx.clip();
    if (pal.bodyShade) {
      const g = ctx.createLinearGradient(seatX, head.y - 34, seatX, seatY + 18);
      g.addColorStop(0.15, sc(pal.body, skin)); g.addColorStop(1, sc(pal.bodyShade, skin));
      ctx.fillStyle = g; ctx.fillRect(-2000, -2000, 4000, 4000);
    }
    const overlap = Math.min(1, Math.abs(yaw) * Math.max(0, pitch));
    const coverage = overlap * overlap * (3 - 2 * overlap);
    const isDome = skin.headSurface === 'dome';
    const htx = headTransform(yaw, pitch, hTilt, hs, isDome);
    const btx = bodyTransform(bw, ph.bodySquash.value, ph.lieIntensity.value, bTilt);
    const cf = skin.shape.cheekFullness;
    const needsJawBody = skin.partGradients.body || skin.regions.some((r) => r.space === 'body') || skin.marks.some((m) => m.space === 'body');
    const jawBody = needsJawBody ? jawSide(false, cf) : null;
    const jawHead = jawSide(true, cf);
    const clipJaw = (pts) => { ctx.translate(head.x, head.y); ctx.beginPath(); polyline(ctx, pts, true, (p) => htx(p, false)); ctx.clip(); };

    if (skin.partGradients.body && jawBody) {
      ctx.save(); clipJaw(jawBody); ctx.translate(-head.x, -head.y);
      fillPartGradient(ctx, skin.partGradients.body, { x: seatX, y: seatY - 78 }, { x: seatX, y: seatY + 16 }, skin);
      ctx.restore();
    }
    if (hasHeadBody) {
      ctx.save(); clipJaw(jawHead); ctx.translate(-head.x, -head.y);
      ctx.beginPath(); path(ctx); ctx.fillStyle = sc(pal.headBody, skin); ctx.fill();
      ctx.restore();
    }
    if (skin.partGradients.head) {
      ctx.save(); clipJaw(jawHead); ctx.translate(-head.x, -head.y);
      fillPartGradient(ctx, skin.partGradients.head, { x: head.x, y: head.y - 44 }, { x: head.x, y: head.y + 40 }, skin);
      ctx.restore();
    }
    const bodyRegions = skin.regions.filter((r) => r.space === 'body');
    if (bodyRegions.length && jawBody) {
      ctx.save(); clipJaw(jawBody); ctx.translate(seatX - head.x, seatY - head.y);
      for (const r of bodyRegions) drawRegion(ctx, r, skin, btx);
      ctx.restore();
    }
    const headRegions = skin.regions.filter((r) => r.space === 'head' || r.space === 'skull');
    if (headRegions.length) {
      ctx.save(); clipJaw(jawHead);
      for (const r of headRegions) drawRegion(ctx, r, skin, (p) => htx(p, r.space === 'skull'));
      ctx.restore();
    }
    for (const mark of skin.marks) {
      if (mark.clipToBib && coverage === 0) continue;
      if (mark.space === 'body' && jawBody) {
        ctx.save(); clipJaw(jawBody); ctx.translate(seatX - head.x, seatY - head.y);
        drawMark(ctx, mark, skin, btx);
        ctx.restore();
      } else if (mark.space === 'head' || mark.space === 'skull') {
        ctx.save();
        if (!skipJawHeadClip(mark)) clipJaw(jawHead); else ctx.translate(head.x, head.y);
        drawMark(ctx, mark, skin, (p) => htx(p, mark.space === 'skull'));
        ctx.restore();
      }
    }
    ctx.restore();
  }
  ctx.restore();

  if (pal.outline) {
    ctx.beginPath(); path(ctx); ctx.strokeStyle = sc(pal.outline, skin); ctx.lineWidth = 1; ctx.stroke();
  }

  ctx.save();
  ctx.translate(seatX, seatY); ctx.rotate(bTilt); ctx.scale(sx, sy);
  ctx.fillStyle = sc(pal.hindPaw || pal.paws, skin);
  ctx.beginPath(); ell(ctx, leftHindX, leftHindY, hindW, leftHindH); ctx.fill();
  if (rightTucked) { ctx.beginPath(); ell(ctx, rightHindX, rightHindY, hindW, rightHindH); ctx.fill(); }
  ctx.strokeStyle = sc(pal.crease, skin, 0.58 * (1 - shared)); ctx.lineWidth = 1.3; ctx.lineCap = 'round';
  ctx.beginPath(); ctx.arc(leftHindX + hindW / 2, leftHindY + leftHindH / 2, 7.5, 0.25, Math.PI - 0.25, false); ctx.stroke();
  if (rightTucked) { ctx.beginPath(); ctx.arc(rightHindX + hindW / 2, rightHindY + rightHindH / 2, 7.5, 0.25, Math.PI - 0.25, false); ctx.stroke(); }
  if (pal.pawPads) {
    ctx.fillStyle = sc(pal.pawPads, skin);
    for (let side = 0; side < (rightTucked ? 2 : 1); side++) {
      const cx = (side ? rightHindX : leftHindX) + hindW / 2;
      const cy = side ? rightHindY + rightHindH / 2 : leftHindY + leftHindH / 2;
      ctx.beginPath(); ctx.ellipse(cx, cy + 1.6, 2.7, 1.9, 0, 0, Math.PI * 2); ctx.fill();
      for (const tx of [-3.4, 0, 3.4]) { const ty = cy - 1.7 - (tx === 0 ? 0.8 : 0); ctx.beginPath(); ctx.ellipse(cx + tx, ty, 1.25, 1.1, 0, 0, Math.PI * 2); ctx.fill(); }
    }
  }
  ctx.restore();
}
