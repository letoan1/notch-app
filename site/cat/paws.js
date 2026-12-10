// Front paws, idle legs and limbs. Port of CatRenderer.swift (KuroCat by chanke17, MIT).
import { css } from './color.js';
import { STD, RIG, OUTLINE, OUTLINE_W, sc, smooth, smoothstep, layer, drawMark, drawRegion, fillPartGradient } from './body.js';
import { LEFT_PAW_REST, RIGHT_PAW_REST } from './physics.js';

const same = (a, b) => a && b && a.r === b.r && a.g === b.g && a.b === b.b && a.a === b.a;
const quadPoint = (p0, p1, p2, t) => { const m = 1 - t; return { x: m * m * p0.x + 2 * m * t * p1.x + t * t * p2.x, y: m * m * p0.y + 2 * m * t * p1.y + t * t * p2.y }; };
const quadTangent = (p0, p1, p2, t) => { const m = 1 - t; return { x: 2 * m * (p1.x - p0.x) + 2 * t * (p2.x - p1.x), y: 2 * m * (p1.y - p0.y) + 2 * t * (p2.y - p1.y) }; };
const isClassicBlackRim = (skin) => skin.id === 'builtin:0' || (!skin.palette.points && !skin.palette.outline && !skin.idleLegsTinted
  && !skin.marks.length && !skin.regions.length && 0.2126 * skin.palette.body.r + 0.7152 * skin.palette.body.g + 0.0722 * skin.palette.body.b < 0.12);

export function drawLimb(ctx, start, control, end, startWidth, endWidth, outlineOnLeftSide, outlineAlpha, skin, frontPaw = false, outlineOnly = false) {
  const pal = skin.palette;
  const L = [], R = [];
  for (let i = 0; i <= 14; i++) {
    const t = i / 14, p = quadPoint(start, control, end, t), tan = quadTangent(start, control, end, t);
    const len = Math.max(0.001, Math.hypot(tan.x, tan.y)), nx = -tan.y / len, ny = tan.x / len;
    const hw = (startWidth + (endWidth - startWidth) * t) * 0.5;
    L.push({ x: p.x + nx * hw, y: p.y + ny * hw }); R.push({ x: p.x - nx * hw, y: p.y - ny * hw });
  }
  const tan0 = quadTangent(start, control, end, 0), l0 = Math.max(0.001, Math.hypot(tan0.x, tan0.y));
  const limb = (g) => {
    g.moveTo(L[0].x, L[0].y);
    for (const p of L.slice(1)) g.lineTo(p.x, p.y);
    for (const p of [...R].reverse()) g.lineTo(p.x, p.y);
    g.quadraticCurveTo(start.x - tan0.x / l0 * startWidth * 0.5, start.y - tan0.y / l0 * startWidth * 0.5, L[0].x, L[0].y);
    g.closePath();
  };
  const pawR = endWidth * 0.58;
  const paw = (g) => { g.moveTo(end.x + pawR, end.y); g.ellipse(end.x, end.y, pawR, pawR * 0.85, 0, 0, Math.PI * 2); };
  const lineColor = pal.outline || pal.crease;
  ctx.save();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  if (outlineOnly) {
    ctx.strokeStyle = css(OUTLINE); ctx.lineWidth = OUTLINE_W * 2;
    for (const edge of [L, R]) { ctx.beginPath(); edge.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.stroke(); }
    ctx.beginPath(); paw(ctx); ctx.stroke();
    ctx.restore(); return;
  }
  const isLeftArm = frontPaw && !outlineOnLeftSide;
  const space = frontPaw ? (isLeftArm ? 'leftArm' : 'rightArm') : 'hindLeg';
  const sideSign = isLeftArm ? 1 : -1;
  const pawCol = frontPaw ? pal.paws : (pal.hindPaw || pal.paws);
  const pawOverlay = (col, a = 0.70, b = 0.86) => layer(ctx, (g) => {
    g.fillStyle = '#fff'; g.beginPath(); limb(g); g.fill(); g.beginPath(); paw(g); g.fill();
    g.globalCompositeOperation = 'source-in';
    const gr = g.createLinearGradient(start.x, start.y, end.x, end.y);
    gr.addColorStop(a, sc(col, skin, 0)); gr.addColorStop(b, sc(col, skin));
    g.fillStyle = gr; g.fillRect(-2000, -2000, 4000, 4000);
  });
  const base = frontPaw ? pal.legs : (pal.hindLeg || pal.legs);
  const grad = skin.partGradients[space];
  if (grad) {
    ctx.save(); ctx.beginPath(); limb(ctx); ctx.clip(); fillPartGradient(ctx, grad, start, end, skin); ctx.restore();
  } else if (frontPaw && pal.belly && !same(pal.belly, base)) {
    ctx.save(); ctx.beginPath(); limb(ctx); ctx.clip();
    const gr = ctx.createLinearGradient(start.x, start.y, end.x, end.y);
    gr.addColorStop(0, sc(pal.belly, skin)); gr.addColorStop(0.3, sc(base, skin));
    ctx.fillStyle = gr; ctx.fillRect(-2000, -2000, 4000, 4000); ctx.restore();
  } else { ctx.beginPath(); limb(ctx); ctx.fillStyle = sc(base, skin); ctx.fill(); }
  if (skin.regions.some((r) => r.space === space) || skin.marks.some((m) => m.space === space)) {
    const map = (pt) => {
      const t = Math.max(0, Math.min(1, pt.x / 100)), p = quadPoint(start, control, end, t), tan = quadTangent(start, control, end, t);
      const len = Math.max(0.001, Math.hypot(tan.x, tan.y)), nx = -tan.y / len, ny = tan.x / len;
      const off = sideSign * (pt.y / 10) * (startWidth + (endWidth - startWidth) * t) * 0.5;
      return { x: p.x + nx * off, y: p.y + ny * off };
    };
    ctx.save(); ctx.beginPath(); limb(ctx); ctx.clip();
    for (const r of skin.regions) if (r.space === space) drawRegion(ctx, r, skin, map);
    for (const m of skin.marks) if (m.space === space) drawMark(ctx, m, skin, map);
    ctx.restore();
  }
  if (grad) {
    ctx.beginPath(); paw(ctx); ctx.fillStyle = sc(grad.to, skin); ctx.fill();
    if (!same(pawCol, grad.to)) pawOverlay(pawCol);
  } else if (same(pawCol, base)) {
    ctx.beginPath(); paw(ctx); ctx.fillStyle = sc(pawCol, skin); ctx.fill();
  } else {
    ctx.beginPath(); paw(ctx); ctx.fillStyle = sc(base, skin); ctx.fill();
    pawOverlay(pawCol);
  }
  const edge = outlineOnLeftSide ? L : R;
  ctx.strokeStyle = sc(pal.crease, skin, outlineAlpha * 0.9); ctx.lineWidth = 1.35;
  ctx.beginPath();
  const endIdx = Math.floor((edge.length - 1) * 0.68);
  ctx.moveTo(edge[2].x, edge[2].y);
  for (let i = 3; i <= endIdx; i++) ctx.lineTo(edge[i].x, edge[i].y);
  ctx.stroke();
  void lineColor;
  ctx.restore();
}

function drawIdleLeg(ctx, top, bottom, isLeft, skin, outlineOnly) {
  if (outlineOnly) return;
  const pal = skin.palette, s = isLeft ? -1 : 1;
  const leg = (g) => {
    g.moveTo(top.x + s * 8.5, top.y);
    g.quadraticCurveTo(top.x + s * 9.5, (top.y + bottom.y) / 2, bottom.x + s * 7.5, bottom.y - 1);
    g.quadraticCurveTo(bottom.x + s * 7, bottom.y + 5.2, bottom.x + s * 0.8, bottom.y + 5.2);
    g.quadraticCurveTo(bottom.x - s * 6.2, bottom.y + 5.2, bottom.x - s * 6, bottom.y - 1);
    g.quadraticCurveTo(top.x - s * 6.5, (top.y + bottom.y) / 2, top.x - s * 7, top.y + 4);
    g.closePath();
  };
  ctx.save();
  const space = isLeft ? 'leftArm' : 'rightArm';
  const grad = skin.partGradients[space];
  const end = { x: bottom.x, y: bottom.y + 5 };
  const clipLeg = () => { ctx.beginPath(); leg(ctx); ctx.clip(); };
  if (grad) { ctx.save(); clipLeg(); fillPartGradient(ctx, grad, top, end, skin); ctx.restore(); }
  else if (skin.idleLegsTinted) {
    ctx.save(); clipLeg();
    const g = ctx.createLinearGradient(top.x, top.y, end.x, end.y);
    g.addColorStop(0.04, sc(pal.legs, skin, 0)); g.addColorStop(0.32, sc(pal.legs, skin)); g.addColorStop(1, sc(pal.legs, skin));
    ctx.fillStyle = g; ctx.fillRect(-2000, -2000, 4000, 4000); ctx.restore();
  }
  if (skin.regions.some((r) => r.space === space) || skin.marks.some((m) => m.space === space)) {
    const map = (p) => { const t = Math.max(0, Math.min(1, p.x / 100)); return { x: top.x + (bottom.x - top.x) * t + s * (p.y / 10) * (8 - 1.2 * t), y: top.y + (bottom.y - top.y) * t }; };
    ctx.save(); clipLeg();
    for (const r of skin.regions) if (r.space === space) drawRegion(ctx, r, skin, map);
    for (const m of skin.marks) if (m.space === space) drawMark(ctx, m, skin, map);
    ctx.restore();
  }
  // whiteOutline is on in Roost: white rim under the cuff
  ctx.save();
  ctx.strokeStyle = css(OUTLINE); ctx.lineWidth = OUTLINE_W * 1.8; ctx.lineCap = 'round';
  ctx.beginPath(); ctx.arc(bottom.x, bottom.y - 1.5, 7.2, 0.15, Math.PI - 0.15, false); ctx.stroke();
  ctx.restore();
  const cuffGrad = () => {
    ctx.save(); clipLeg();
    const g = ctx.createLinearGradient(top.x, top.y, end.x, end.y);
    g.addColorStop(0.58, sc(pal.paws, skin, 0)); g.addColorStop(0.78, sc(pal.paws, skin)); g.addColorStop(1, sc(pal.paws, skin));
    ctx.fillStyle = g; ctx.fillRect(-2000, -2000, 4000, 4000); ctx.restore();
  };
  if (grad) { if (!same(pal.paws, grad.to)) cuffGrad(); }
  else if (skin.idleLegsTinted && !same(pal.paws, pal.legs)) cuffGrad();
  else { ctx.beginPath(); ctx.roundRect(bottom.x - 7.5, bottom.y - 13, 15, 18, 6.5); ctx.fillStyle = sc(pal.paws, skin); ctx.fill(); }
  ctx.strokeStyle = isClassicBlackRim(skin) ? css({ ...OUTLINE, a: OUTLINE.a * 0.75 }) : sc(pal.crease, skin);
  ctx.lineWidth = 1.45; ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(top.x + s * 8.5, top.y); ctx.quadraticCurveTo(top.x + s * 9.5, (top.y + bottom.y) / 2, bottom.x + s * 7.5, bottom.y - 1);
  ctx.moveTo(top.x - s * 7, top.y + 4); ctx.quadraticCurveTo(top.x - s * 6.5, (top.y + bottom.y) / 2, bottom.x - s * 6, bottom.y - 1);
  ctx.stroke();
  ctx.restore();
}

export function drawFrontPaws(ctx, seatX, seatY, breath, ph, skin, outlineOnly = false) {
  const lPos = ph.leftPaw.point, rPos = ph.rightPaw.point;
  const lDist = Math.hypot(lPos.x - LEFT_PAW_REST.x, lPos.y - LEFT_PAW_REST.y);
  const rDist = Math.hypot(rPos.x - RIGHT_PAW_REST.x, rPos.y - RIGHT_PAW_REST.y);
  const bd = STD, S = skin.shape, bw = S.bodyWidth;
  const lieS = smooth(ph.lieIntensity.value);
  const headBottom = 126 + bd.headLift + lieS * 60 + ph.headOffsetY.value + ph.headPitch.value * 4.8 + breath * 1.1;
  const shX = bd.shoulderX * bw * S.armSpacing;
  const pal = skin.palette;
  const approved = !pal.points && pal.belly && same(pal.belly, pal.legs) && !skin.idleLegsTinted && skin.marks.length > 0;
  const depth = Math.max(16, (approved ? 43 : 49) - S.armRootY);
  const chin = Math.abs(Math.sin(ph.headTilt.value)) * 20 * S.cheekFullness * S.headScale + Math.max(0, S.headScale - 1) * 32;
  const faceBottom = headBottom + (approved ? 52 : 51) + chin;
  const sy = ph.bodySquash.value * (1 - lieS * RIG.lieSquash);
  const sx = (1 + (1 - ph.bodySquash.value) * RIG.squashWiden) * (1 + lieS * RIG.lieWiden);
  const c = Math.cos(ph.bodyTilt.value), s = Math.sin(ph.bodyTilt.value);
  const shoulder = (x) => ({ x: seatX + x * sx * c + depth * sy * s,
    y: Math.max(seatY + x * sx * s - depth * sy * c, faceBottom - Math.max(0, -S.armRootY) * 0.6) });
  const lS = shoulder(-shX), rS = shoulder(shX);
  const lTop = { x: lS.x + lieS * 5, y: lS.y + lieS * 16 }, rTop = { x: rS.x - lieS * 5, y: rS.y + lieS * 16 };
  const idleBotX = bd.idleBotX * bw * S.armSpacing - lieS * 4.5;
  const idleBotY = Math.max(Math.max(lTop.y, rTop.y) + 14, seatY + 12 + (S.armLength - 1) * 16 + lieS * 12);
  const idleAlpha = 1 - smoothstep(0.48, 0.78, lieS);
  const flare = (S.armLength - 1) * 18;
  const idle = (top, bottom, isLeft) => {
    if (idleAlpha <= 0.01) return;
    if (!outlineOnly && idleAlpha < 0.995) layer(ctx, (g) => drawIdleLeg(g, top, bottom, isLeft, skin, false), idleAlpha);
    else drawIdleLeg(ctx, top, bottom, isLeft, skin, outlineOnly);
  };
  if (lDist < 6 && !ph.leftPawOnMouse && !ph.leftPawTyping) idle(lTop, { x: seatX - idleBotX, y: idleBotY }, true);
  else {
    const mid = { x: (lS.x + lPos.x) / 2 - (ph.leftPawOnMouse ? 8 : 6) - flare, y: (lS.y + lPos.y) / 2 - 6 + flare * 0.4 };
    drawLimb(ctx, lS, mid, lPos, bd.limbStartW, bd.limbEndW, false, 0.78, skin, true, outlineOnly);
  }
  if (rDist < 6 && !ph.rightPawTyping) idle(rTop, { x: seatX + idleBotX, y: idleBotY }, false);
  else {
    const mid = { x: (rS.x + rPos.x) / 2 + 4 + flare, y: (rS.y + rPos.y) / 2 - 6 + flare * 0.4 };
    drawLimb(ctx, rS, mid, rPos, bd.limbStartW, bd.limbEndW, true, 0.78, skin, true, outlineOnly);
  }
}

export function drawHindFoot(ctx, seatX, seatY, ph, skin, outlineOnly = false) {
  const S = skin.shape;
  const hip = { x: seatX + 26 * S.bodyWidth + S.hindLegRootX, y: seatY + 2 + S.hindLegRootY };
  const raw = ph.hindFoot.point;
  const target = { x: hip.x + (raw.x - hip.x) * S.hindLegReach, y: hip.y + (raw.y - hip.y) * S.hindLegReach };
  const mid = { x: (hip.x + target.x) / 2 + 10 * S.hindLegReach, y: (hip.y + target.y) / 2 - 8 * S.hindLegReach };
  drawLimb(ctx, hip, mid, target, 15 * S.hindLegWidth, 12 * S.hindLegWidth, true, 0.85 * ph.hindFootActive.value, skin, false, outlineOnly);
}
